import { cookies } from 'next/headers';
import { getUser } from './db';
import argon2 from 'argon2';

const ARGON2_OPTIONS = {
  type: argon2.argon2id,
  memoryCost: 65536,
  timeCost: 3,
  parallelism: 4,
  hashLength: 32,
  saltLength: 16,
};

export async function hashPassword(password: string): Promise<string> {
  return argon2.hash(password, ARGON2_OPTIONS);
}

export async function verifyPassword(hash: string, password: string): Promise<boolean> {
  try {
    return await argon2.verify(hash, password);
  } catch {
    return false;
  }
}

export interface SessionUser {
  username: string;
  role: string;
}

export async function authenticate(username: string, password: string): Promise<SessionUser | null> {
  const user = await getUser(username);
  if (!user) return null;
  const valid = await verifyPassword(user.passwordHash, password);
  if (!valid) return null;
  return { username: user.username, role: user.role };
}

export async function getSession(): Promise<SessionUser | null> {
  const cookieStore = await cookies();
  const session = cookieStore.get('dcn-session');
  if (!session?.value) return null;
  try {
    const data = JSON.parse(Buffer.from(session.value, 'base64').toString());
    if (!data.username || !data.role) return null;
    const user = await getUser(data.username);
    if (!user) return null;
    return data;
  } catch {
    return null;
  }
}

export function createSessionToken(user: SessionUser): string {
  return Buffer.from(JSON.stringify(user)).toString('base64');
}
