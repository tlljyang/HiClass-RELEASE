# DCN Server Stress Test Report

## Test Environment

| Item | Description |
|------|-------------|
| Server | C++ IOCP (ServerCLI.exe), 64 worker threads, Windows 11 |
| Database | PostgreSQL (remote), 2,394 courses, 5 users |
| Database Server | Windows Server 2022 Datacenter, 18-core 3.6GHz, ~200MB RAM for PostgreSQL, WAN Direct (Latency: 140+ ms) |
| Encryption | AES-256-GCM + SHA-256 key derivation, fully encrypted communication |
| Test Client | Python asyncio script, localhost 127.0.0.1:50000 |
| Test Users | admin (admin role), student1-3 (student role), guest (student role) |
| Operation Types | QUERY COURSE / INSTRUCTOR / TIMESLOT, ADD, UPDATE, DELETE |
| Ops per Session | 2-5 random operations + LOGIN/LOGOUT |
| Request Timeout | 30 seconds |
| Test Mode | Server restarted and 60-second cooldown before each concurrency level |

## Test Results

| Concurrency | Connections | Requests | Success | Failures | Success Rate | P50 (ms) | P99 (ms) | Max (ms) | QPS |
|-------------|-------------|----------|---------|----------|--------------|----------|----------|----------|-----|
| 5 | 5 | 28 | 28 | 0 | 100.0% | 297 | 396 | 396 | 17.1 |
| 10 | 10 | 60 | 60 | 0 | 100.0% | 631 | 1,923 | 1,923 | 12.7 |
| 16 | 16 | 81 | 81 | 0 | 100.0% | 49 | 1,778 | 1,778 | 31.9 |
| 64 | 64 | 293 | 143 | 150 | 48.8% | 1,419 | 3,881 | 3,906 | 16.2 |
| 96 | 96 | 381 | 170 | 211 | 44.6% | 1,058 | 3,856 | 4,042 | 14.1 |
| 100 | 100 | 279 | 214 | 65 | 76.7% | 1,330 | 8,160 | 8,348 | 7.6 |
