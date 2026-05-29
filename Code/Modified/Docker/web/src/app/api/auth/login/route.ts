import { NextRequest, NextResponse } from 'next/server';
export const dynamic = 'force-dynamic';
import { authenticate, createSessionToken } from '@/lib/auth';
import { addLog } from '@/lib/db';

export async function POST(req: NextRequest) {
  const { username, password } = await req.json();
  if (!username || !password) return NextResponse.json({ error: 'Missing fields' }, { status: 400 });

  const user = await authenticate(username, password);
  if (!user) {
    await addLog('WARN', `Failed login attempt for '${username}'`);
    return NextResponse.json({ error: 'Invalid credentials' }, { status: 401 });
  }

  await addLog('INFO', `User '${username}' logged in via web`);
  const token = createSessionToken(user);
  const res = NextResponse.json({ user });
  res.cookies.set('dcn-session', token, { httpOnly: true, path: '/', maxAge: 86400 });
  return res;
}

export async function DELETE() {
  const res = NextResponse.json({ ok: true });
  res.cookies.set('dcn-session', '', { httpOnly: true, path: '/', maxAge: 0 });
  return res;
}
