import { Pool } from 'pg';

const pool = new Pool({ connectionString: process.env.DATABASE_URL, max: 20 });

export interface Course {
  code: string; title: string; section: string; instructor: string;
  day: string; startTime: string; endTime: string; classroom: string;
  must: string; mustnot: string;
}

export interface User {
  username: string; passwordHash: string; role: string;
}

export async function queryCoursesByCode(code: string): Promise<Course[]> {
  const { rows } = await pool.query(
    `SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot
     FROM courses WHERE UPPER(code) LIKE '%' || UPPER($1) || '%'`, [code]);
  return rows;
}

export async function queryCoursesByInstructor(instructor: string): Promise<Course[]> {
  const { rows } = await pool.query(
    `SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot
     FROM courses WHERE UPPER(instructor) LIKE '%' || UPPER($1) || '%'`, [instructor]);
  return rows;
}

export async function queryAllCourses(): Promise<Course[]> {
  const { rows } = await pool.query(
    `SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot FROM courses`);
  return rows;
}

export async function queryCoursesByTimeslot(day: string, time: string): Promise<Course[]> {
  const { rows } = await pool.query(
    `SELECT code,title,section,instructor,day,"startTime","endTime",classroom,must,mustnot
     FROM courses WHERE UPPER(day) LIKE '%' || UPPER($1) || '%' AND "startTime" LIKE '%' || $2 || '%'`, [day, time]);
  return rows;
}

export async function checkConflict(c: Course, excludeCode = '', excludeSection = ''): Promise<string> {
  const { rows } = await pool.query(
    `SELECT code, section, instructor, classroom FROM courses
     WHERE day = $1
     AND "startTime" < $2 AND "endTime" > $3
     AND (instructor = $4 OR classroom = $5)
     AND NOT (code = $6 AND section = $7)`,
    [c.day, c.endTime, c.startTime, c.instructor, c.classroom, excludeCode, excludeSection]);
  const parts: string[] = [];
  for (const r of rows) {
    let msg = `${r.code} Sec.${r.section}`;
    if (r.instructor === c.instructor) msg += ' (instructor conflict)';
    if (r.classroom === c.classroom) msg += ' (classroom conflict)';
    parts.push(msg);
  }
  return parts.join('; ');
}

export async function addCourse(c: Course): Promise<{ ok: boolean; conflict?: string }> {
  if (c.day && c.startTime && c.endTime && c.instructor && c.classroom) {
    const conflict = await checkConflict(c);
    if (conflict) return { ok: false, conflict: 'Time conflict: ' + conflict };
  }
  const result = await pool.query(
    `INSERT INTO courses(code,title,section,instructor,day,"startTime","endTime",classroom)
     SELECT $1,$2,$3,$4,$5,$6,$7,$8
     WHERE NOT EXISTS (SELECT 1 FROM courses WHERE code=$1 AND section=$3 AND day=$5 AND "startTime"=$6)`,
    [c.code, c.title, c.section, c.instructor, c.day, c.startTime, c.endTime, c.classroom]);
  return { ok: (result.rowCount ?? 0) > 0 };
}

export async function updateCourse(code: string, section: string, data: Partial<Course>): Promise<{ ok: boolean; conflict?: string }> {
  const { rows: existing } = await pool.query(
    `SELECT code,title,section,instructor,day,"startTime","endTime",classroom FROM courses WHERE code=$1 AND section=$2`,
    [code, section]);
  if (existing.length === 0) return { ok: false };

  const merged: Course = { ...existing[0], ...data };
  if (merged.day && merged.startTime && merged.endTime && merged.instructor && merged.classroom) {
    const conflict = await checkConflict(merged, code, section);
    if (conflict) return { ok: false, conflict: 'Time conflict: ' + conflict };
  }

  const fields: string[] = []; const values: string[] = []; let idx = 1;
  for (const [k, v] of Object.entries(data)) {
    if (v && k !== 'code') {
      const col = k === 'startTime' || k === 'endTime' ? `"${k}"` : k;
      fields.push(`${col}=$${idx}`); values.push(v); idx++;
    }
  }
  if (fields.length === 0) return { ok: false };
  values.push(code, section);
  const result = await pool.query(
    `UPDATE courses SET ${fields.join(',')} WHERE code=$${idx} AND section=$${idx+1}`, values);
  return { ok: (result.rowCount ?? 0) > 0 };
}

export async function deleteCourse(code: string, section: string): Promise<boolean> {
  const result = await pool.query('DELETE FROM courses WHERE code=$1 AND section=$2', [code, section]);
  return (result.rowCount ?? 0) > 0;
}

export async function getUser(username: string): Promise<User | null> {
  const { rows } = await pool.query('SELECT username, "passwordHash", role FROM users WHERE username=$1', [username]);
  return rows[0] ?? null;
}

export async function getCourseCount(): Promise<number> {
  const { rows } = await pool.query('SELECT COUNT(*)::int as count FROM courses');
  return rows[0].count;
}

export async function addLog(level: string, message: string) {
  await pool.query('INSERT INTO server_logs (level, message) VALUES ($1, $2)', [level, message]);
}

export async function getLogs(limit = 200): Promise<{ id: number; timestamp: string; level: string; message: string }[]> {
  const { rows } = await pool.query(
    'SELECT id, timestamp::text, level, message FROM server_logs ORDER BY id DESC LIMIT $1', [limit]);
  return rows;
}

export async function getConnections(): Promise<any[]> {
  const { rows } = await pool.query(
    'SELECT id, ip, port, username, role, connected_at::text as connected_at, bytes_sent, bytes_received, active FROM tcp_connections WHERE active=TRUE ORDER BY connected_at DESC');
  return rows;
}
