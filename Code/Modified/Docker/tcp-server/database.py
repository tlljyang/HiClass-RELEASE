"""PostgreSQL database operations - port of C++ Database.cpp"""

import psycopg2
import psycopg2.extras
from protocol import Course


class Database:
    def __init__(self, host, port, user, password, dbname):
        self._dsn = (f"host={host} port={port} user={user} "
                     f"password={password} dbname={dbname} connect_timeout=10")
        self._conn = None

    def _ensure(self):
        if self._conn and not self._conn.closed:
            try:
                self._conn.cursor().execute("SELECT 1")
                return True
            except Exception:
                self._conn.close()
        try:
            self._conn = psycopg2.connect(self._dsn)
            return True
        except Exception as e:
            print(f"[DB] connection failed: {e}")
            self._conn = None
            return False

    def _row_to_course(self, row):
        return Course(
            code=row[0], title=row[1], section=row[2],
            instructor=row[3], day=row[4],
            startTime=row[5], endTime=row[6], classroom=row[7],
            must=row[8] if len(row) > 8 and row[8] else "",
            mustnot=row[9] if len(row) > 9 and row[9] else "",
        )

    def query_by_course(self, code):
        if not self._ensure():
            return []
        with self._conn.cursor() as cur:
            cur.execute(
                'SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot '
                "FROM courses WHERE UPPER(code) LIKE '%' || UPPER(%s) || '%'", (code,))
            return [self._row_to_course(r) for r in cur.fetchall()]

    def query_by_instructor(self, instructor):
        if not self._ensure():
            return []
        with self._conn.cursor() as cur:
            cur.execute(
                'SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot '
                "FROM courses WHERE UPPER(instructor) LIKE '%' || UPPER(%s) || '%'", (instructor,))
            return [self._row_to_course(r) for r in cur.fetchall()]

    def query_all(self):
        if not self._ensure():
            return []
        with self._conn.cursor() as cur:
            cur.execute(
                'SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot '
                'FROM courses')
            return [self._row_to_course(r) for r in cur.fetchall()]

    def query_by_timeslot(self, day, time_range):
        if not self._ensure():
            return []
        with self._conn.cursor() as cur:
            cur.execute(
                'SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot '
                "FROM courses WHERE UPPER(day) LIKE '%' || UPPER(%s) || '%' "
                "AND \"startTime\" LIKE '%' || %s || '%'", (day, time_range))
            return [self._row_to_course(r) for r in cur.fetchall()]

    def check_conflict(self, c: Course, exclude_code="", exclude_section=""):
        if not self._ensure():
            return ""
        with self._conn.cursor() as cur:
            cur.execute(
                'SELECT code, section, instructor, classroom FROM courses '
                'WHERE day = %s '
                'AND "startTime" < %s AND "endTime" > %s '
                'AND (instructor = %s OR classroom = %s) '
                'AND NOT (code = %s AND section = %s)',
                (c.day, c.endTime, c.startTime,
                 c.instructor, c.classroom,
                 exclude_code, exclude_section))
            rows = cur.fetchall()
        parts = []
        for r in rows:
            msg = f"{r[0]} Sec.{r[1]}"
            if r[2] == c.instructor:
                msg += " (instructor conflict)"
            if r[3] == c.classroom:
                msg += " (classroom conflict)"
            parts.append(msg)
        return "; ".join(parts)

    def add_course(self, c: Course):
        if not self._ensure():
            return False, ""
        if c.day and c.startTime and c.endTime and c.instructor and c.classroom:
            conflict = self.check_conflict(c)
            if conflict:
                return False, "Time conflict: " + conflict
        with self._conn.cursor() as cur:
            cur.execute(
                'INSERT INTO courses(code,title,section,instructor,day,"startTime","endTime",classroom) '
                'SELECT %s,%s,%s,%s,%s,%s,%s,%s '
                'WHERE NOT EXISTS (SELECT 1 FROM courses WHERE code=%s AND section=%s AND day=%s AND "startTime"=%s)',
                (c.code, c.title, c.section, c.instructor, c.day,
                 c.startTime, c.endTime, c.classroom,
                 c.code, c.section, c.day, c.startTime))
            ok = cur.rowcount == 1
            self._conn.commit()
            return ok, ""

    def update_course(self, code, section, new_data: Course):
        if not self._ensure():
            return False, ""
        with self._conn.cursor() as cur:
            cur.execute(
                'SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot '
                'FROM courses WHERE code=%s AND section=%s', (code, section))
            row = cur.fetchone()
            if not row:
                return False, ""
            merged = Course(code=row[0], title=row[1], section=row[2],
                            instructor=row[3], day=row[4],
                            startTime=row[5], endTime=row[6], classroom=row[7])
        if new_data.title:       merged.title = new_data.title
        if new_data.section:     merged.section = new_data.section
        if new_data.instructor:  merged.instructor = new_data.instructor
        if new_data.day:         merged.day = new_data.day
        if new_data.startTime:   merged.startTime = new_data.startTime
        if new_data.endTime:     merged.endTime = new_data.endTime
        if new_data.classroom:   merged.classroom = new_data.classroom

        conflict = self.check_conflict(merged, code, section)
        if conflict:
            return False, "Time conflict: " + conflict

        clauses = []
        values = []
        fields = [
            ("title", new_data.title), ("section", new_data.section),
            ("instructor", new_data.instructor), ("day", new_data.day),
            ("startTime", new_data.startTime), ("endTime", new_data.endTime),
            ("classroom", new_data.classroom),
        ]
        for name, val in fields:
            if val:
                clauses.append(f'"{name}"=%s')
                values.append(val)
        if not clauses:
            return False, ""
        values.extend([code, section])
        sql = f"UPDATE courses SET {','.join(clauses)} WHERE code=%s AND section=%s"
        with self._conn.cursor() as cur:
            cur.execute(sql, values)
            ok = cur.rowcount > 0
            self._conn.commit()
            return ok, ""

    def delete_course(self, code, section):
        if not self._ensure():
            return False
        with self._conn.cursor() as cur:
            cur.execute("DELETE FROM courses WHERE code=%s AND section=%s", (code, section))
            ok = cur.rowcount > 0
            self._conn.commit()
            return ok

    def count_courses(self):
        if not self._ensure():
            return 0
        with self._conn.cursor() as cur:
            cur.execute("SELECT COUNT(*) FROM courses")
            return cur.fetchone()[0]
