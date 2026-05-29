"""Protobuf-based protocol — replaces text protocol"""

from dataclasses import dataclass, field
from enum import Enum
from typing import List

import dcn_pb2


class RequestType(Enum):
    LOGIN = "LOGIN"
    LOGOUT = "LOGOUT"
    QUERY_COURSE = "QUERY_COURSE"
    QUERY_INSTRUCTOR = "QUERY_INSTRUCTOR"
    QUERY_ALL = "QUERY_ALL"
    QUERY_TIMESLOT = "QUERY_TIMESLOT"
    ADD_COURSE = "ADD_COURSE"
    UPDATE_COURSE = "UPDATE_COURSE"
    DELETE_COURSE = "DELETE_COURSE"
    BLOCK_COURSE = "BLOCK_COURSE"
    UNBLOCK_COURSE = "UNBLOCK_COURSE"
    UPDATE_PROFILE = "UPDATE_PROFILE"
    LIST_USERS = "LIST_USERS"
    CREATE_USER = "CREATE_USER"
    UPDATE_USER = "UPDATE_USER"
    UNKNOWN = "UNKNOWN"


class ResponseStatus(Enum):
    SUCCESS = "SUCCESS"
    FAILURE = "FAILURE"
    ERROR_MALFORMED = "ERROR_MALFORMED"
    ERROR_UNAUTHORIZED = "ERROR_UNAUTHORIZED"
    ERROR_NOT_FOUND = "ERROR_NOT_FOUND"


@dataclass
class Course:
    code: str = ""
    title: str = ""
    section: str = ""
    instructor: str = ""
    day: str = ""
    startTime: str = ""
    endTime: str = ""
    classroom: str = ""
    must: str = ""
    mustnot: str = ""


@dataclass
class UserInfo:
    username: str = ""
    role: str = ""


@dataclass
class Request:
    type: RequestType = RequestType.UNKNOWN
    username: str = ""
    password: str = ""
    param1: str = ""
    param2: str = ""
    param3: str = ""
    course_data: Course = field(default_factory=Course)


@dataclass
class Response:
    status: ResponseStatus = ResponseStatus.FAILURE
    message: str = ""
    courses: List[Course] = field(default_factory=list)
    users: List[UserInfo] = field(default_factory=list)


# --- Proto <-> Internal conversion ---

_PROTO_REQUEST_MAP = {
    dcn_pb2.LOGIN: RequestType.LOGIN,
    dcn_pb2.LOGOUT: RequestType.LOGOUT,
    dcn_pb2.QUERY_COURSE: RequestType.QUERY_COURSE,
    dcn_pb2.QUERY_INSTRUCTOR: RequestType.QUERY_INSTRUCTOR,
    dcn_pb2.QUERY_ALL: RequestType.QUERY_ALL,
    dcn_pb2.QUERY_TIMESLOT: RequestType.QUERY_TIMESLOT,
    dcn_pb2.ADD_COURSE: RequestType.ADD_COURSE,
    dcn_pb2.UPDATE_COURSE: RequestType.UPDATE_COURSE,
    dcn_pb2.DELETE_COURSE: RequestType.DELETE_COURSE,
    dcn_pb2.BLOCK_COURSE: RequestType.BLOCK_COURSE,
    dcn_pb2.UNBLOCK_COURSE: RequestType.UNBLOCK_COURSE,
    dcn_pb2.UPDATE_PROFILE: RequestType.UPDATE_PROFILE,
    dcn_pb2.LIST_USERS: RequestType.LIST_USERS,
    dcn_pb2.CREATE_USER: RequestType.CREATE_USER,
    dcn_pb2.UPDATE_USER: RequestType.UPDATE_USER,
}

_PROTO_STATUS_MAP = {
    ResponseStatus.SUCCESS: dcn_pb2.SUCCESS,
    ResponseStatus.FAILURE: dcn_pb2.FAILURE,
    ResponseStatus.ERROR_MALFORMED: dcn_pb2.ERROR_MALFORMED,
    ResponseStatus.ERROR_UNAUTHORIZED: dcn_pb2.ERROR_UNAUTHORIZED,
    ResponseStatus.ERROR_NOT_FOUND: dcn_pb2.ERROR_NOT_FOUND,
}

_PROTO_STATUS_RMAP = {v: k for k, v in _PROTO_STATUS_MAP.items()}


def _course_from_proto(pc) -> Course:
    return Course(
        code=pc.code, title=pc.title, section=pc.section,
        instructor=pc.instructor, day=pc.day,
        startTime=pc.start_time, endTime=pc.end_time,
        classroom=pc.classroom, must=pc.must, mustnot=pc.mustnot,
    )


def parse_request(data: bytes) -> Request:
    proto = dcn_pb2.Request()
    proto.ParseFromString(data)
    req = Request()
    req.type = _PROTO_REQUEST_MAP.get(proto.type, RequestType.UNKNOWN)
    req.username = proto.username
    req.password = proto.password
    req.param1 = proto.param1
    req.param2 = proto.param2
    req.param3 = proto.param3
    if proto.HasField("course_data"):
        req.course_data = _course_from_proto(proto.course_data)
    return req


def serialize_response(resp: Response) -> bytes:
    proto = dcn_pb2.Response()
    proto.status = _PROTO_STATUS_MAP.get(resp.status, dcn_pb2.FAILURE)
    proto.message = resp.message
    for c in resp.courses:
        pc = proto.courses.add()
        pc.code = c.code
        pc.title = c.title
        pc.section = c.section
        pc.instructor = c.instructor
        pc.day = c.day
        pc.start_time = c.startTime
        pc.end_time = c.endTime
        pc.classroom = c.classroom
        pc.must = c.must
        pc.mustnot = c.mustnot
    for u in resp.users:
        pu = proto.users.add()
        pu.username = u.username
        pu.role = u.role
    return proto.SerializeToString()


# --- Header helpers ---

MAGIC = b'\xDC\xA1'
VERSION = 0x01
HEADER_SIZE = 8
MAX_PAYLOAD = 16 * 1024 * 1024
FLAG_RESPONSE = 0x01
FLAG_NOTIFY = 0x02


def build_header(flags: int, payload_len: int) -> bytes:
    return MAGIC + bytes([VERSION, flags]) + payload_len.to_bytes(4, 'big')


def parse_header(header: bytes):
    if len(header) < HEADER_SIZE:
        return None, None
    if header[0] != 0xDC or header[1] != 0xA1 or header[2] != VERSION:
        return None, None
    flags = header[3]
    payload_len = int.from_bytes(header[4:8], 'big')
    if payload_len > MAX_PAYLOAD:
        return None, None
    return flags, payload_len
