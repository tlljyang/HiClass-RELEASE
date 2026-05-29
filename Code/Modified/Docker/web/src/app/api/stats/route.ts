import { NextResponse } from 'next/server';
export const dynamic = 'force-dynamic';
import { getStats, getStatsHistory } from '@/lib/redis';
import { getCourseCount } from '@/lib/db';

export async function GET() {
  const [stats, history, courseCount] = await Promise.all([
    getStats(), getStatsHistory(), getCourseCount()
  ]);
  return NextResponse.json({ ...stats, courseCount, history });
}
