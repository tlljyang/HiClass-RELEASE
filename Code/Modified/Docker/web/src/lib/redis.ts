import Redis from 'ioredis';

let redis: Redis | null = null;

export function getRedis(): Redis {
  if (!redis) redis = new Redis(process.env.REDIS_URL || 'redis://redis:6379/0');
  return redis;
}

export async function getCached<T>(key: string, ttl: number, fetcher: () => Promise<T>): Promise<T> {
  const r = getRedis();
  const cached = await r.get(key);
  if (cached) return JSON.parse(cached);
  const data = await fetcher();
  await r.set(key, JSON.stringify(data), 'EX', ttl);
  return data;
}

export async function getStats() {
  const r = getRedis();
  const raw = await r.get('system_stats');
  if (raw) {
    const s = JSON.parse(raw);
    const h = Math.floor(s.uptime / 3600);
    const m = Math.floor((s.uptime % 3600) / 60);
    const sec = s.uptime % 60;
    return {
      cpu: s.cpu ?? 0,
      memory: s.memory ?? 0,
      netTx: s.netTx ?? 0,
      netRx: s.netRx ?? 0,
      clients: s.clients ?? 0,
      uptime: `${h}:${String(m).padStart(2, '0')}:${String(sec).padStart(2, '0')}`,
    };
  }
  return { cpu: 0, memory: 0, netTx: 0, netRx: 0, clients: 0, uptime: '0:00:00' };
}

export async function getStatsHistory() {
  const r = getRedis();
  const raw = await r.lrange('stats_history', 0, 59);
  return raw.map(s => JSON.parse(s));
}

export async function getTcpConnections() {
  const r = getRedis();
  const raw = await r.hgetall('tcp_connections');
  return Object.values(raw).map(s => JSON.parse(s));
}
