"""
Server Pressure Test - Binary Protobuf + AES-256-GCM encrypted TCP
Multi-user, multi-operation concurrent stress test
Restarts server before each concurrency level to ensure clean state.
60-second cooldown between levels to flush DB connections and cache.
Concurrency levels: 5, 10, 16, 64, 96, 100
"""

import asyncio
import argparse
import csv
import os
import random
import statistics
import subprocess
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "Code", "Modified", "Docker", "tcp-server"))

from crypto import encrypt_raw, decrypt_raw
from protocol import (
    build_header, parse_header, HEADER_SIZE, MAX_PAYLOAD, FLAG_RESPONSE,
    parse_request, serialize_response,
    Request, RequestType, Response, ResponseStatus, Course,
)
import dcn_pb2

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 50000
PASSPHRASE = "DCN2026SECURE"
LEVELS = [5, 10, 16, 64, 96, 100]
REQUEST_TIMEOUT = 30
READER_LIMIT = 2 ** 16

SERVER_EXE = os.path.join(os.path.dirname(__file__), "..", "Apps", "Server", "CLI", "ServerCLI.exe")

USERS = [
    ("admin", "admin123", "admin"),
    ("student1", "student123", "student"),
    ("student2", "student123", "student"),
    ("student3", "student123", "student"),
    ("guest", "guest123", "student"),
]

COURSE_CODES = [
    "COMP3003", "COMP3013", "COMP3021", "COMP3032",
    "COMP3041", "COMP3051", "COMP3061", "COMP3071",
    "COMP3081", "MATH3011", "MATH3021", "STAT3011",
]

INSTRUCTORS = ["Zhang", "Li", "Chen", "Liu", "Yang", "Wu", "Zhao", "Sun", "Zhou", "Ma", "Huang", "Gao", "Lin", "Xu"]


def start_server(port):
    exe = os.path.abspath(SERVER_EXE)
    proc = subprocess.Popen(
        [exe, str(port)],
        cwd=os.path.dirname(exe),
        creationflags=subprocess.CREATE_NEW_CONSOLE,
    )
    for _ in range(30):
        time.sleep(0.5)
        try:
            import socket
            s = socket.create_connection((DEFAULT_HOST, port), timeout=1)
            s.close()
            return proc
        except (ConnectionRefusedError, OSError):
            continue
    proc.kill()
    return None


def stop_server(proc):
    if proc:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=3)


def _build_request(req_type, **kwargs) -> bytes:
    proto = dcn_pb2.Request()
    proto.type = req_type
    for k, v in kwargs.items():
        setattr(proto, k, v)
    return proto.SerializeToString()


def _build_frame(payload: bytes, flags: int = 0x00) -> bytes:
    encrypted = encrypt_raw(payload, PASSPHRASE)
    return build_header(flags, len(encrypted)) + encrypted


async def _read_frame(reader: asyncio.StreamReader) -> tuple:
    header = await asyncio.wait_for(reader.readexactly(HEADER_SIZE), timeout=REQUEST_TIMEOUT)
    flags, payload_len = parse_header(header)
    if flags is None:
        raise ValueError("Invalid header")
    payload = await asyncio.wait_for(reader.readexactly(payload_len), timeout=REQUEST_TIMEOUT)
    return flags, payload


async def send_recv(reader: asyncio.StreamReader, writer: asyncio.StreamWriter,
                    req_type, **kwargs) -> bytes:
    proto_bytes = _build_request(req_type, **kwargs)
    frame = _build_frame(proto_bytes)
    writer.write(frame)
    await writer.drain()
    flags, encrypted = await _read_frame(reader)
    return decrypt_raw(encrypted, PASSPHRASE)


def pick_operations(role: str, count: int) -> list:
    ops = []
    if role == "admin":
        weights = [0.25, 0.15, 0.15, 0.15, 0.15, 0.15]
        names = ["QUERY_COURSE", "QUERY_INSTRUCTOR", "QUERY_TIMESLOT",
                 "ADD", "UPDATE", "DELETE"]
    else:
        weights = [0.40, 0.30, 0.30]
        names = ["QUERY_COURSE", "QUERY_INSTRUCTOR", "QUERY_TIMESLOT"]

    for _ in range(count):
        op = random.choices(names, weights=weights, k=1)[0]
        if op == "QUERY_COURSE":
            ops.append((dcn_pb2.QUERY_COURSE, {"param1": random.choice(COURSE_CODES)}))
        elif op == "QUERY_INSTRUCTOR":
            ops.append((dcn_pb2.QUERY_INSTRUCTOR, {"param1": random.choice(INSTRUCTORS)}))
        elif op == "QUERY_TIMESLOT":
            days = ["Mon", "Tue", "Wed", "Thu", "Fri"]
            ops.append((dcn_pb2.QUERY_TIMESLOT, {"param1": random.choice(days), "param2": "9:00"}))
        elif op == "ADD":
            code = f"TEST{random.randint(1000,9999)}"
            course = dcn_pb2.Course(
                code=code, title="Test Course", section="S1",
                instructor="Test Prof", day="Mon", start_time="9:00",
                end_time="11:00", classroom="R-101")
            ops.append((dcn_pb2.ADD_COURSE, {"course_data": course}))
        elif op == "UPDATE":
            code = random.choice(COURSE_CODES)
            course = dcn_pb2.Course(
                code=code, title="Updated Title", section="A",
                instructor="New Prof", day="Mon", start_time="9:00",
                end_time="11:00", classroom="R-101")
            ops.append((dcn_pb2.UPDATE_COURSE, {"param1": code, "param2": "A", "course_data": course}))
        elif op == "DELETE":
            code = random.choice(COURSE_CODES)
            ops.append((dcn_pb2.DELETE_COURSE, {"param1": code, "param2": "A"}))
    return ops


async def run_session(host: str, port: int, session_id: int) -> dict:
    username, password, role = USERS[session_id % len(USERS)]
    latencies = []
    errors = 0
    success = 0

    try:
        reader, writer = await asyncio.wait_for(
            asyncio.open_connection(host, port, limit=READER_LIMIT), timeout=REQUEST_TIMEOUT
        )
        try:
            # LOGIN
            t0 = time.monotonic()
            resp_data = await send_recv(reader, writer, dcn_pb2.LOGIN,
                                        username=username, password=password)
            lat = time.monotonic() - t0
            if resp_data:
                resp = dcn_pb2.Response()
                resp.ParseFromString(resp_data)
                if resp.status == dcn_pb2.SUCCESS:
                    latencies.append(lat)
                    success += 1
                else:
                    errors += 1
                    return {"latencies": latencies, "success": success, "errors": errors}
            else:
                errors += 1
                return {"latencies": latencies, "success": success, "errors": errors}

            # Mixed operations
            num_ops = random.randint(2, 5)
            ops = pick_operations(role, num_ops)
            for req_type, kwargs in ops:
                t0 = time.monotonic()
                resp_data = await send_recv(reader, writer, req_type, **kwargs)
                lat = time.monotonic() - t0
                if resp_data:
                    latencies.append(lat)
                    success += 1
                else:
                    errors += 1

            # LOGOUT
            t0 = time.monotonic()
            resp_data = await send_recv(reader, writer, dcn_pb2.LOGOUT,
                                        username=username)
            lat = time.monotonic() - t0
            if resp_data:
                latencies.append(lat)
                success += 1
            else:
                errors += 1

        finally:
            writer.close()
            try:
                await writer.wait_closed()
            except Exception:
                pass
    except Exception:
        errors += 3

    return {"latencies": latencies, "success": success, "errors": errors}


async def run_level(host: str, port: int, concurrency: int) -> dict:
    tasks = [run_session(host, port, i) for i in range(concurrency)]
    results = await asyncio.gather(*tasks, return_exceptions=True)

    all_latencies = []
    total_success = 0
    total_errors = 0
    total_requests = 0
    connection_ok = 0

    for r in results:
        if isinstance(r, Exception):
            total_errors += 3
        else:
            all_latencies.extend(r["latencies"])
            total_success += r["success"]
            total_errors += r["errors"]
            total_requests += r["success"] + r["errors"]
            connection_ok += 1

    avg_lat = statistics.mean(all_latencies) if all_latencies else 0
    min_lat = min(all_latencies) if all_latencies else 0
    max_lat = max(all_latencies) if all_latencies else 0
    p50_lat = sorted(all_latencies)[int(len(all_latencies) * 0.50)] if all_latencies else 0
    p99_lat = sorted(all_latencies)[int(len(all_latencies) * 0.99)] if len(all_latencies) > 1 else (max_lat if all_latencies else 0)

    return {
        "concurrency": concurrency,
        "connections": connection_ok,
        "total_requests": total_requests,
        "success": total_success,
        "errors": total_errors,
        "avg_ms": round(avg_lat * 1000, 2),
        "min_ms": round(min_lat * 1000, 2),
        "max_ms": round(max_lat * 1000, 2),
        "p50_ms": round(p50_lat * 1000, 2),
        "p99_ms": round(p99_lat * 1000, 2),
    }


def print_table(results: list[dict]):
    header = (f"{'Conc':>6} | {'Conn':>6} | {'Reqs':>7} | {'OK':>7} | {'Err':>6} | "
              f"{'Avg(ms)':>9} | {'P50(ms)':>9} | {'P99(ms)':>9} | {'Max(ms)':>9} | {'QPS':>8}")
    print(header)
    print("-" * len(header))
    for r in results:
        print(f"{r['concurrency']:>6} | {r['connections']:>6} | {r['total_requests']:>7} | "
              f"{r['success']:>7} | {r['errors']:>6} | "
              f"{r['avg_ms']:>9} | {r['p50_ms']:>9} | {r['p99_ms']:>9} | {r['max_ms']:>9} | "
              f"{r['req_per_sec']:>8.1f}")


def save_csv(results: list[dict], path: str):
    fields = ["concurrency", "connections", "total_requests", "success", "errors",
              "avg_ms", "min_ms", "p50_ms", "p99_ms", "max_ms", "elapsed_s", "req_per_sec"]
    with open(path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fields)
        writer.writeheader()
        writer.writerows(results)


async def main():
    parser = argparse.ArgumentParser(description="DCN Server Pressure Test (Binary Protobuf)")
    parser.add_argument("--host", default=DEFAULT_HOST)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--levels", type=int, nargs="+", default=LEVELS)
    args = parser.parse_args()

    print(f"DCN Server Pressure Test (Binary Protobuf Protocol)")
    print(f"Target: {args.host}:{args.port}")
    print(f"Levels: {args.levels}")
    print(f"Users:  {len(USERS)} ({', '.join(u[0] for u in USERS)})")
    print(f"Server: {os.path.abspath(SERVER_EXE)}")
    print(f"Mode:   Restart server before each level, 60s cooldown between levels")
    print(f"Ops:    LOGIN, QUERY COURSE/INSTRUCTOR/TIMESLOT, ADD, UPDATE, DELETE, LOGOUT")
    print()

    results = []
    for level in args.levels:
        print(f"--- concurrency={level}: stopping previous server & cooling down 60s ---", flush=True)
        subprocess.run(["taskkill", "/F", "/IM", "ServerCLI.exe"],
                       capture_output=True, timeout=10)
        time.sleep(60)

        print(f"--- concurrency={level}: starting server ---", flush=True)
        server_proc = start_server(args.port)
        if server_proc is None:
            print(f"  Server failed to start! Skipping level {level}.")
            results.append({
                "concurrency": level, "connections": 0, "total_requests": level * 6,
                "success": 0, "errors": level * 6,
                "avg_ms": 0, "min_ms": 0, "max_ms": 0, "p50_ms": 0, "p99_ms": 0,
                "elapsed_s": 0, "req_per_sec": 0,
            })
            continue

        print(f"  Server PID={server_proc.pid}, testing...", end=" ", flush=True)
        t_start = time.monotonic()
        result = await run_level(args.host, args.port, level)
        elapsed = time.monotonic() - t_start
        result["elapsed_s"] = round(elapsed, 2)
        result["req_per_sec"] = round(result["success"] / elapsed, 1) if elapsed > 0 else 0
        results.append(result)
        print(f"done ({elapsed:.1f}s, {result['req_per_sec']} req/s, "
              f"{result['success']}/{result['total_requests']} OK)")

        print(f"  Stopping server PID={server_proc.pid}...", flush=True)
        stop_server(server_proc)

    print()
    print_table(results)

    csv_path = os.path.join(os.path.dirname(__file__), "results.csv")
    save_csv(results, csv_path)
    print(f"\nResults saved to {csv_path}")


if __name__ == "__main__":
    asyncio.run(main())
