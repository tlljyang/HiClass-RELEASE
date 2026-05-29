"""
xlsx_to_courses_db.py
将课程Excel文件导入PostgreSQL courses表的脚本

用法:
    python xlsx_to_courses_db.py [xlsx文件路径]

默认读取同目录下的 Course_List_and_Timetable_Semester_2_of_AY2025-26_20260224.xlsx
"""

import sys
import os
import re
import openpyxl
import psycopg2

# ============ 配置 ============
DB_HOST = ""
DB_PORT = 0
DB_USER = ""
DB_PASS = ""
DB_NAME = ""
DB_TABLE = "courses"

# Excel列索引 (0-based): A=0, B=1, ... L=11, M=12
COL_CODE = 0          # Course Code
COL_TITLE_SESSION = 1 # Course Title & Session
COL_INSTRUCTOR = 7    # Teachers
COL_SCHEDULE = 8      # Class Schedule
COL_CLASSROOM = 10    # Classroom
COL_REQUIREMENTS = 11 # Requirements

DEFAULT_XLSX = os.path.join(
    os.path.dirname(os.path.abspath(__file__)),
    "CourseList.xlsx"
)


def parse_title_section(raw):
    """从 'Advanced Accounting I (1001)' 中提取 title 和 section"""
    raw = str(raw).strip()
    m = re.match(r'(.+?)\s*\((\d+)\)\s*$', raw)
    if m:
        return m.group(1).strip(), m.group(2)
    return raw, ''


def parse_schedule(raw):
    """从 'Mon 15:00-16:50' 中提取 day, startTime, endTime"""
    raw = str(raw).strip()
    m = re.match(r'(\w+)\s+(\d{1,2}:\d{2})-(\d{1,2}:\d{2})', raw)
    if m:
        return m.group(1), m.group(2), m.group(3)
    return raw, '', ''


def parse_requirements(raw):
    """
    从 Requirements 列解析 must 和 mustnot。
    must: 修读过的课程代码 + 专业要求
    mustnot: 未曾修读过的课程代码 + 专业限制
    """
    req = str(raw).strip()
    if not req:
        return None, None

    must_courses = re.findall(r'(?<!未曾)修读过([A-Z]{2,4}\d{3,5}(?:\d{4})?)', req)
    mustnot_courses = re.findall(r'未曾修读过([A-Z]{2,4}\d{3,5}(?:\d{4})?)', req)
    must_majors = re.findall(r'专业为([A-Z]+(?:-[A-Z]+)?(?:\s*\(.*?\))?)', req)
    mustnot_majors = re.findall(r'专业不能为([A-Z]+(?:-[A-Z]+)?(?:\s*\(.*?\))?)', req)

    must_parts = must_courses + must_majors
    mustnot_parts = mustnot_courses + mustnot_majors

    must = ','.join(must_parts) if must_parts else None
    mustnot = ','.join(mustnot_parts) if mustnot_parts else None
    return must, mustnot


def read_xlsx(path):
    """读取Excel文件，返回解析后的行列表"""
    print(f"读取文件: {path}")
    wb = openpyxl.load_workbook(path, data_only=True)
    ws = wb.active

    rows = []
    skipped = 0
    for row in ws.iter_rows(min_row=3, max_row=ws.max_row, min_col=1, max_col=13, values_only=True):
        code = row[COL_CODE]
        if not code or not str(code).strip():
            skipped += 1
            continue

        code = str(code).strip()
        title, section = parse_title_section(row[COL_TITLE_SESSION])
        instructor = str(row[COL_INSTRUCTOR] or '').strip()
        day, start_time, end_time = parse_schedule(row[COL_SCHEDULE])
        classroom = str(row[COL_CLASSROOM] or '').strip()
        must, mustnot = parse_requirements(row[COL_REQUIREMENTS])

        rows.append((code, title, section, instructor, day, start_time, end_time, classroom, must, mustnot))

    print(f"解析完成: {len(rows)} 行有效, {skipped} 行跳过")
    return rows


def insert_to_db(rows, truncate=True):
    """将数据插入数据库"""
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, user=DB_USER,
        password=DB_PASS, dbname=DB_NAME
    )
    conn.autocommit = False
    cur = conn.cursor()

    try:
        if truncate:
            cur.execute(f'TRUNCATE TABLE {DB_TABLE} RESTART IDENTITY;')
            print("已清空表数据")

        insert_sql = f"""
            INSERT INTO {DB_TABLE} (code, title, section, instructor, day, "startTime", "endTime", classroom, must, mustnot)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        """

        # 过滤掉必填字段为空的行
        valid = [r for r in rows if all(r[i] for i in range(8))]
        skipped = len(rows) - len(valid)

        cur.executemany(insert_sql, valid)
        conn.commit()
        print(f"成功插入 {cur.rowcount} 行, 跳过 {skipped} 行(必填字段为空)")
    except Exception as e:
        conn.rollback()
        print(f"插入失败: {e}")
        raise
    finally:
        conn.close()


def validate():
    """验证数据库中的数据"""
    conn = psycopg2.connect(
        host=DB_HOST, port=DB_PORT, user=DB_USER,
        password=DB_PASS, dbname=DB_NAME
    )
    cur = conn.cursor()

    cur.execute(f'SELECT count(*) FROM {DB_TABLE}')
    total = cur.fetchone()[0]
    print(f"\n--- 验证结果 ---")
    print(f"总行数: {total}")

    cur.execute(f"""
        SELECT
            SUM(CASE WHEN code='' THEN 1 ELSE 0 END),
            SUM(CASE WHEN title='' THEN 1 ELSE 0 END),
            SUM(CASE WHEN section='' THEN 1 ELSE 0 END),
            SUM(CASE WHEN instructor='' THEN 1 ELSE 0 END),
            SUM(CASE WHEN day='' THEN 1 ELSE 0 END),
            SUM(CASE WHEN "startTime"='' THEN 1 ELSE 0 END),
            SUM(CASE WHEN "endTime"='' THEN 1 ELSE 0 END),
            SUM(CASE WHEN classroom='' THEN 1 ELSE 0 END)
        FROM {DB_TABLE}
    """)
    empties = cur.fetchone()
    fields = ['code','title','section','instructor','day','startTime','endTime','classroom']
    for f, e in zip(fields, empties):
        status = "OK" if e == 0 else f"FAIL({e} empty)"
        print(f"  {f}: {status}")

    cur.execute(f'SELECT COUNT(DISTINCT code) FROM {DB_TABLE}')
    print(f"不同课程数: {cur.fetchone()[0]}")

    cur.execute(f'SELECT COUNT(*) FROM {DB_TABLE} WHERE must IS NOT NULL')
    print(f"有先修要求(must): {cur.fetchone()[0]}")
    cur.execute(f'SELECT COUNT(*) FROM {DB_TABLE} WHERE mustnot IS NOT NULL')
    print(f"有反先修要求(mustnot): {cur.fetchone()[0]}")

    conn.close()


def main():
    xlsx_path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_XLSX

    if not os.path.exists(xlsx_path):
        print(f"文件不存在: {xlsx_path}")
        sys.exit(1)

    rows = read_xlsx(xlsx_path)
    insert_to_db(rows, truncate=True)
    validate()
    print("\n完成!")


if __name__ == "__main__":
    main()
    
# TODO：在业务逻辑里面用上先修反先修（课程规划功能）