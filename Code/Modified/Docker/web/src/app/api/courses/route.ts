import { NextRequest, NextResponse } from 'next/server';
export const dynamic = 'force-dynamic';
import { getSession } from '@/lib/auth';
import {
  queryCoursesByCode, queryCoursesByInstructor, queryAllCourses,
  queryCoursesByTimeslot, addCourse, updateCourse, deleteCourse, addLog
} from '@/lib/db';

export async function GET(req: NextRequest) {
  const session = await getSession();
  if (!session) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });

  const { searchParams } = new URL(req.url);
  const type = searchParams.get('type');
  const param1 = searchParams.get('param1') || '';
  const param2 = searchParams.get('param2') || '';

  let courses;
  switch (type) {
    case 'code': courses = await queryCoursesByCode(param1); break;
    case 'instructor': courses = await queryCoursesByInstructor(param1); break;
    case 'timeslot': courses = await queryCoursesByTimeslot(param1, param2); break;
    default: courses = await queryAllCourses();
  }
  return NextResponse.json({ courses });
}

export async function POST(req: NextRequest) {
  const session = await getSession();
  if (!session || session.role !== 'admin') return NextResponse.json({ error: 'Unauthorized' }, { status: 403 });
  const c = await req.json();
  if (!c.code) return NextResponse.json({ error: 'Course code required' }, { status: 400 });
  const { ok, conflict } = await addCourse(c);
  if (ok) { await addLog('INFO', `Admin '${session.username}' added course: ${c.code}`); return NextResponse.json({ ok: true }); }
  if (conflict) return NextResponse.json({ error: conflict }, { status: 409 });
  return NextResponse.json({ error: 'Course already exists' }, { status: 409 });
}

export async function PUT(req: NextRequest) {
  const session = await getSession();
  if (!session || session.role !== 'admin') return NextResponse.json({ error: 'Unauthorized' }, { status: 403 });
  const { code, section, data } = await req.json();
  const { ok, conflict } = await updateCourse(code, section, data);
  if (ok) { await addLog('INFO', `Admin '${session.username}' updated course: ${code}`); return NextResponse.json({ ok: true }); }
  if (conflict) return NextResponse.json({ error: conflict }, { status: 409 });
  return NextResponse.json({ error: 'Course not found' }, { status: 404 });
}

export async function DELETE(req: NextRequest) {
  const session = await getSession();
  if (!session || session.role !== 'admin') return NextResponse.json({ error: 'Unauthorized' }, { status: 403 });
  const { searchParams } = new URL(req.url);
  const code = searchParams.get('code') || '';
  const section = searchParams.get('section') || '';
  const ok = await deleteCourse(code, section);
  if (ok) { await addLog('INFO', `Admin '${session.username}' deleted course: ${code}`); return NextResponse.json({ ok: true }); }
  return NextResponse.json({ error: 'Course not found' }, { status: 404 });
}
