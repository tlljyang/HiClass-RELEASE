"""Background tasks: system stats collection, connection cleanup"""

import os
import time
import json
import redis
import psycopg2

from celery_app import app

REDIS_URL = os.environ.get("REDIS_URL", "redis://localhost:6379/0")
PG_HOST = os.environ.get("PG_HOST", "localhost")
PG_PORT = int(os.environ.get("PG_PORT", "5432"))
PG_USER = os.environ.get("PG_USER", "dcn")
PG_PASSWORD = os.environ.get("PG_PASSWORD", "dcn123456")
PG_DB = os.environ.get("PG_DB", "dcn")

START_TIME = time.time()


def get_redis():
    return redis.from_url(REDIS_URL)


def get_db():
    return psycopg2.connect(
        f"host={PG_HOST} port={PG_PORT} user={PG_USER} "
        f"password={PG_PASSWORD} dbname={PG_DB} connect_timeout=10")


@app.task
def collect_system_stats():
    """Collect CPU, memory, network stats and store in Redis."""
    try:
        r = get_redis()

        # CPU usage from /proc/stat
        cpu = 0.0
        try:
            with open("/proc/stat") as f:
                line = f.readline()
            fields = line.split()[1:]
            total = sum(int(x) for x in fields)
            idle = int(fields[3])
            prev = r.get("cpu_prev")
            if prev:
                pdata = json.loads(prev)
                ptotal = pdata["total"]
                pidle = pdata["idle"]
                diff_total = total - ptotal
                diff_idle = idle - pidle
                if diff_total > 0:
                    cpu = (1.0 - diff_idle / diff_total) * 100.0
            r.set("cpu_prev", json.dumps({"total": total, "idle": idle}))
        except Exception:
            cpu = 0.0

        # Memory from /proc/meminfo
        mem = 0.0
        try:
            info = {}
            with open("/proc/meminfo") as f:
                for line in f:
                    parts = line.split()
                    info[parts[0].rstrip(":")] = int(parts[1])
            total = info.get("MemTotal", 1)
            available = info.get("MemAvailable", 0)
            mem = ((total - available) / total) * 100.0
        except Exception:
            mem = 0.0

        # Network from /proc/net/dev
        net_tx = 0
        net_rx = 0
        try:
            with open("/proc/net/dev") as f:
                f.readline()
                f.readline()
                for line in f:
                    parts = line.split()
                    iface = parts[0].rstrip(":")
                    if iface == "lo":
                        continue
                    net_rx += int(parts[1])
                    net_tx += int(parts[9])
        except Exception:
            pass

        prev_net = r.get("net_prev")
        if prev_net:
            pdata = json.loads(prev_net)
            prev_net_tx = pdata.get("tx", 0)
            prev_net_rx = pdata.get("rx", 0)
        else:
            prev_net_tx = 0
            prev_net_rx = 0
        r.set("net_prev", json.dumps({"tx": net_tx, "rx": net_rx}))

        uptime = int(time.time() - START_TIME)
        conns = r.hlen("tcp_connections") or 0

        # Course count
        course_count = 0
        try:
            conn = get_db()
            with conn.cursor() as cur:
                cur.execute("SELECT COUNT(*) FROM courses")
                course_count = cur.fetchone()[0]
            conn.close()
        except Exception:
            pass

        stats = {
            "cpu": round(cpu, 1),
            "memory": round(mem, 1),
            "netTx": net_tx,
            "netRx": net_rx,
            "netTxRate": net_tx - prev_net_tx,
            "netRxRate": net_rx - prev_net_rx,
            "clients": conns,
            "uptime": uptime,
            "courseCount": course_count,
        }
        r.set("system_stats", json.dumps(stats))

        # Store history (last 100 entries)
        key = "stats_history"
        r.lpush(key, json.dumps({"t": time.strftime("%H:%M:%S"), "cpu": stats["cpu"], "mem": stats["memory"]}))
        r.ltrim(key, 0, 99)

    except Exception as e:
        print(f"[Stats] Error: {e}")


@app.task
def cleanup_stale_connections():
    """Remove stale TCP connection entries from Redis."""
    try:
        r = get_redis()
        conns = r.hgetall("tcp_connections")
        now = time.time()
        stale_threshold = 24 * 3600
        for cid, data in conns.items():
            try:
                info = json.loads(data)
                connected_at_str = info.get("connected_at", "")
                if connected_at_str:
                    connected_at = time.mktime(time.strptime(connected_at_str, "%Y-%m-%dT%H:%M:%SZ"))
                    if now - connected_at > stale_threshold:
                        r.hdel("tcp_connections", cid)
                else:
                    r.hdel("tcp_connections", cid)
            except Exception:
                r.hdel("tcp_connections", cid)
    except Exception:
        pass
