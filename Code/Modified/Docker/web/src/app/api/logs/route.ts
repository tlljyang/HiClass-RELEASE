import { NextResponse } from 'next/server';
export const dynamic = 'force-dynamic';
import { getLogs } from '@/lib/db';
import { getSession } from '@/lib/auth';

export async function GET() {
  const session = await getSession();
  if (!session) return NextResponse.json({ error: 'Unauthorized' }, { status: 401 });
  const logs = await getLogs(300);
  return NextResponse.json({ logs });
}
