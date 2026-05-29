"""Asyncio TCP server for Android client compatibility - port of C++ Server"""

import asyncio
import os
import struct
import time
import json
import redis
import threading

from crypto import encrypt_raw, decrypt_raw
from protocol import (
    Request, RequestType, Response, ResponseStatus,
    parse_request, serialize_response, Course,
    UserInfo,
    build_header, parse_header, HEADER_SIZE, MAX_PAYLOAD,
    FLAG_RESPONSE, FLAG_NOTIFY,
)
from database import Database
from user_manager import UserManager, AuthResult

PG_HOST = os.environ.get("PG_HOST", "localhost")
PG_PORT = int(os.environ.get("PG_PORT", "5432"))
PG_USER = os.environ.get("PG_USER", "dcn")
PG_PASSWORD = os.environ.get("PG_PASSWORD", "dcn123456")
PG_DB = os.environ.get("PG_DB", "dcn")
TCP_PORT = int(os.environ.get("TCP_PORT", "50001"))
REDIS_URL = os.environ.get("REDIS_URL", "redis://localhost:6379/0")

PASSPHRASE = "DCN2026SECURE"

db = Database(PG_HOST, PG_PORT, PG_USER, PG_PASSWORD, PG_DB)
user_mgr = UserManager(PG_HOST, PG_PORT, PG_USER, PG_PASSWORD, PG_DB)
redis_client = redis.from_url(REDIS_URL)

START_TIME = time.time()

# Per-user blocked courses: username -> set of "code|section"
_blocked_lock = threading.Lock()
_blocked_courses = {}  # username -> set of "code|section"


def _handle_login(req: Request) -> Response:
    if not req.username or not req.password:
        return Response(ResponseStatus.ERROR_MALFORMED, "Missing username or password")
    result = user_mgr.authenticate(req.username, req.password)
    if result == AuthResult.SUCCESS:
        role = user_mgr.get_role(req.username)
        return Response(ResponseStatus.SUCCESS, f"Login successful|{role}")
    elif result == AuthResult.INVALID_PASSWORD:
        return Response(ResponseStatus.FAILURE, "Invalid password")
    return Response(ResponseStatus.ERROR_NOT_FOUND, "User not found")


def _handle_query(req: Request) -> Response:
    if req.type == RequestType.QUERY_COURSE:
        results = db.query_by_course(req.param1)
        if not results:
            return Response(ResponseStatus.ERROR_NOT_FOUND, "No courses found")
        return Response(ResponseStatus.SUCCESS,
                        f"Found {len(results)} course(s)", results)
    elif req.type == RequestType.QUERY_INSTRUCTOR:
        results = db.query_by_instructor(req.param1)
        if not results:
            return Response(ResponseStatus.ERROR_NOT_FOUND, "No courses found for instructor")
        return Response(ResponseStatus.SUCCESS,
                        f"Found {len(results)} course(s)", results)
    elif req.type == RequestType.QUERY_ALL:
        results = db.query_all()
        return Response(ResponseStatus.SUCCESS,
                        f"Total {len(results)} course(s)", results)
    elif req.type == RequestType.QUERY_TIMESLOT:
        results = db.query_by_timeslot(req.param1, req.param2)
        if not results:
            return Response(ResponseStatus.ERROR_NOT_FOUND, "No courses found for timeslot")
        return Response(ResponseStatus.SUCCESS,
                        f"Found {len(results)} course(s)", results)
    return Response(ResponseStatus.ERROR_MALFORMED, "Invalid query type")


def _handle_add(req: Request, username: str, role: str) -> Response:
    if role != "admin":
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Admin access required")
    if not req.course_data.code:
        return Response(ResponseStatus.ERROR_MALFORMED, "Course code is required")
    ok, conflict = db.add_course(req.course_data)
    if ok:
        print(f"[INFO] Admin '{username}' added course: {req.course_data.code}")
        return Response(ResponseStatus.SUCCESS, "Course added successfully")
    if conflict:
        return Response(ResponseStatus.FAILURE, conflict)
    return Response(ResponseStatus.FAILURE, "Course already exists")


def _handle_update(req: Request, username: str, role: str) -> Response:
    if role != "admin":
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Admin access required")
    ok, conflict = db.update_course(req.param1, req.param2, req.course_data)
    if ok:
        print(f"[INFO] Admin '{username}' updated course: {req.param1}")
        return Response(ResponseStatus.SUCCESS, "Course updated successfully")
    if conflict:
        return Response(ResponseStatus.FAILURE, conflict)
    return Response(ResponseStatus.ERROR_NOT_FOUND, "Course not found")


def _handle_delete(req: Request, username: str, role: str) -> Response:
    if role != "admin":
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Admin access required")
    if db.delete_course(req.param1, req.param2):
        print(f"[INFO] Admin '{username}' deleted course: {req.param1}")
        return Response(ResponseStatus.SUCCESS, "Course deleted successfully")
    return Response(ResponseStatus.ERROR_NOT_FOUND, "Course not found")


def handle_request(req: Request, username: str, role: str) -> Response:
    if req.type == RequestType.LOGIN:
        return _handle_login(req)
    elif req.type == RequestType.LOGOUT:
        print(f"[INFO] User '{username}' logged out")
        return Response(ResponseStatus.SUCCESS, "Logged out")
    elif req.type in (RequestType.QUERY_COURSE, RequestType.QUERY_INSTRUCTOR,
                      RequestType.QUERY_ALL, RequestType.QUERY_TIMESLOT):
        resp = _handle_query(req)
        # Filter blocked courses
        if username and resp.status == ResponseStatus.SUCCESS:
            with _blocked_lock:
                blocked = _blocked_courses.get(username, set())
            if blocked:
                resp.courses = [c for c in resp.courses
                                if f"{c.code}|{c.section}" not in blocked]
        return resp
    elif req.type == RequestType.ADD_COURSE:
        return _handle_add(req, username, role)
    elif req.type == RequestType.UPDATE_COURSE:
        return _handle_update(req, username, role)
    elif req.type == RequestType.DELETE_COURSE:
        return _handle_delete(req, username, role)
    elif req.type == RequestType.BLOCK_COURSE:
        return _handle_block(req, username)
    elif req.type == RequestType.UNBLOCK_COURSE:
        return _handle_unblock(req, username)
    elif req.type == RequestType.UPDATE_PROFILE:
        return _handle_update_profile(req, username, role)
    elif req.type == RequestType.LIST_USERS:
        return _handle_list_users(username, role)
    elif req.type == RequestType.CREATE_USER:
        return _handle_create_user(req, username, role)
    elif req.type == RequestType.UPDATE_USER:
        return _handle_update_user(req, username, role)
    return Response(ResponseStatus.ERROR_MALFORMED, "Unknown command")


def _handle_block(req: Request, username: str) -> Response:
    if not username or not req.param1:
        return Response(ResponseStatus.ERROR_MALFORMED, "Missing username or course code")
    key = f"{req.param1}|{req.param2}"
    with _blocked_lock:
        _blocked_courses.setdefault(username, set()).add(key)
    print(f"[INFO] User '{username}' blocked course: {key}")
    return Response(ResponseStatus.SUCCESS, "Course blocked")


def _handle_unblock(req: Request, username: str) -> Response:
    if not username:
        return Response(ResponseStatus.ERROR_MALFORMED, "Missing username")
    with _blocked_lock:
        if username in _blocked_courses:
            if req.param1:
                _blocked_courses[username].discard(f"{req.param1}|{req.param2}")
            else:
                _blocked_courses[username].clear()
    return Response(ResponseStatus.SUCCESS, "Course unblocked")


def _handle_update_profile(req: Request, username: str, role: str) -> Response:
    if not username:
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Not logged in")
    if role == "sudo":
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Sudo cannot update own profile here")
    if req.param1:
        if user_mgr.user_exists(req.param1):
            return Response(ResponseStatus.FAILURE, "Username already taken")
        if not user_mgr.update_username(username, req.param1):
            return Response(ResponseStatus.FAILURE, "Failed to update username")
        print(f"[INFO] User '{username}' renamed to '{req.param1}'")
    if req.password:
        if not user_mgr.update_password(username, req.password):
            return Response(ResponseStatus.FAILURE, "Failed to update password")
        print(f"[INFO] User '{username}' updated password")
    return Response(ResponseStatus.SUCCESS, "Profile updated")


def _handle_list_users(username: str, role: str) -> Response:
    if role != "sudo":
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Sudo access required")
    users = user_mgr.list_users()
    user_infos = [UserInfo(u["username"], u["role"]) for u in users]
    return Response(ResponseStatus.SUCCESS, f"Found {len(user_infos)} user(s)", users=user_infos)


def _handle_create_user(req: Request, username: str, role: str) -> Response:
    if role != "sudo":
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Sudo access required")
    if not req.username or not req.password:
        return Response(ResponseStatus.ERROR_MALFORMED, "Username and password are required")
    if user_mgr.user_exists(req.username):
        return Response(ResponseStatus.FAILURE, "User already exists")
    new_role = req.param1 if req.param1 else "student"
    if new_role not in ("admin", "student"):
        return Response(ResponseStatus.ERROR_MALFORMED, "Invalid role")
    if user_mgr.create_user(req.username, req.password, new_role):
        print(f"[INFO] Sudo '{username}' created user: {req.username} ({new_role})")
        return Response(ResponseStatus.SUCCESS, "User created successfully")
    return Response(ResponseStatus.FAILURE, "Failed to create user")


def _handle_update_user(req: Request, username: str, role: str) -> Response:
    if role != "sudo":
        return Response(ResponseStatus.ERROR_UNAUTHORIZED, "Sudo access required")
    if not req.param1:
        return Response(ResponseStatus.ERROR_MALFORMED, "Target username is required")
    if not user_mgr.user_exists(req.param1):
        return Response(ResponseStatus.ERROR_NOT_FOUND, "User not found")
    new_username = req.param2 if req.param2 else req.param1
    new_role = req.param3 if req.param3 else "student"
    if req.password:
        if user_mgr.update_user(req.param1, new_username, req.password, new_role):
            print(f"[INFO] Sudo '{username}' updated user: {req.param1}")
            return Response(ResponseStatus.SUCCESS, "User updated successfully")
    else:
        current = req.param1
        if new_username != req.param1:
            if not user_mgr.update_username(req.param1, new_username):
                return Response(ResponseStatus.FAILURE, "Failed to update username")
            current = new_username
        if new_role:
            if not user_mgr.update_role(current, new_role):
                return Response(ResponseStatus.FAILURE, "Failed to update role")
        print(f"[INFO] Sudo '{username}' updated user: {req.param1}")
        return Response(ResponseStatus.SUCCESS, "User updated successfully")
    return Response(ResponseStatus.FAILURE, "Failed to update user")


def _build_frame(flags: int, protobuf_data: bytes) -> bytes:
    encrypted = encrypt_raw(protobuf_data, PASSPHRASE)
    return build_header(flags, len(encrypted)) + encrypted


class ClientSession:
    def __init__(self, reader, writer):
        self.reader = reader
        self.writer = writer
        self.username = ""
        self.role = ""
        self.bytes_sent = 0
        self.bytes_received = 0
        peer = writer.get_extra_info("peername")
        self.ip = peer[0] if peer else "0.0.0.0"
        self.port = peer[1] if peer else 0
        self.connect_time = time.time()

    async def register_in_redis(self):
        try:
            conn_data = json.dumps({
                "id": id(self),
                "ip": self.ip,
                "port": self.port,
                "username": self.username,
                "role": self.role,
                "connected_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(self.connect_time)),
                "bytes_sent": self.bytes_sent,
                "bytes_received": self.bytes_received,
            })
            redis_client.hset("tcp_connections", str(id(self)), conn_data)
            redis_client.incr("tcp_client_count")
        except Exception:
            pass

    async def unregister_from_redis(self):
        try:
            redis_client.hdel("tcp_connections", str(id(self)))
            redis_client.decr("tcp_client_count")
        except Exception:
            pass

    async def update_redis(self):
        try:
            conn_data = json.dumps({
                "id": id(self),
                "ip": self.ip,
                "port": self.port,
                "username": self.username,
                "role": self.role,
                "connected_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(self.connect_time)),
                "bytes_sent": self.bytes_sent,
                "bytes_received": self.bytes_received,
            })
            redis_client.hset("tcp_connections", str(id(self)), conn_data)
        except Exception:
            pass


async def _read_frame(reader: asyncio.StreamReader) -> tuple:
    header = await reader.readexactly(HEADER_SIZE)
    flags, payload_len = parse_header(header)
    if flags is None:
        raise ValueError("Invalid header")
    payload = await reader.readexactly(payload_len)
    return flags, payload


async def client_handler(reader, writer):
    session = ClientSession(reader, writer)
    print(f"[INFO] New connection from {session.ip}:{session.port}")
    await session.register_in_redis()

    try:
        while True:
            flags, encrypted = await _read_frame(reader)
            session.bytes_received += HEADER_SIZE + len(encrypted)

            raw = decrypt_raw(encrypted, PASSPHRASE)
            if not raw:
                continue

            req = parse_request(raw)
            if req.type == RequestType.LOGIN:
                resp = handle_request(req, session.username, session.role)
                if resp.status == ResponseStatus.SUCCESS:
                    session.username = req.username
                    session.role = resp.message.split("|")[-1] if "|" in resp.message else ""
            elif req.type == RequestType.LOGOUT:
                resp = handle_request(req, session.username, session.role)
                session.username = ""
                session.role = ""
            elif req.type == RequestType.UPDATE_PROFILE:
                resp = handle_request(req, session.username, session.role)
                if resp.status == ResponseStatus.SUCCESS and req.param1:
                    session.username = req.param1
            else:
                resp = handle_request(req, session.username, session.role)

            resp_proto = serialize_response(resp)
            frame = _build_frame(FLAG_RESPONSE, resp_proto)
            writer.write(frame)
            await writer.drain()
            session.bytes_sent += len(frame)
            await session.update_redis()
    except (ConnectionResetError, asyncio.IncompleteReadError, BrokenPipeError,
            ValueError):
        pass
    finally:
        print(f"[INFO] Disconnected: {session.ip}:{session.port} (user={session.username or 'anon'})")
        await session.unregister_from_redis()
        writer.close()
        try:
            await writer.wait_closed()
        except Exception:
            pass


async def stats_updater():
    while True:
        try:
            uptime = int(time.time() - START_TIME)
            course_count = db.count_courses()
            conns = redis_client.hlen("tcp_connections") or 0
            stats = json.dumps({
                "uptime": uptime,
                "clients": conns,
                "courseCount": course_count,
            })
            redis_client.set("tcp_server_stats", stats)
            try:
                import psycopg2
                conn = psycopg2.connect(
                    f"host={PG_HOST} port={PG_PORT} user={PG_USER} "
                    f"password={PG_PASSWORD} dbname={PG_DB} connect_timeout=5")
                with conn.cursor() as cur:
                    cur.execute(
                        "INSERT INTO server_logs (level, message) VALUES (%s, %s)",
                        ("INFO", f"Stats update: {conns} clients, {course_count} courses, uptime {uptime}s"))
                    conn.commit()
                conn.close()
            except Exception:
                pass
        except Exception:
            pass
        await asyncio.sleep(5)


async def main():
    print(f"[INFO] TCP Server starting on port {TCP_PORT}")
    print(f"[INFO] Connecting to PostgreSQL at {PG_HOST}:{PG_PORT}/{PG_DB}")

    server = await asyncio.start_server(client_handler, "0.0.0.0", TCP_PORT)
    asyncio.create_task(stats_updater())
    print(f"[INFO] TCP Server listening on 0.0.0.0:{TCP_PORT}")

    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
