/*
 * Protocol.h
 * Binary Protobuf protocol with 8-byte length-prefix framing
 * Wire format: [0xDC 0xA1][ver 0x01][flags][uint32_BE len][encrypted protobuf payload]
 * 李珺阳 26/5/27
 */
#pragma once
#include <string>
#include <vector>
#include <cstdint>
#include <cstring>
#include "dcn.pb.h"

enum class RequestType {
    LOGIN,
    LOGOUT,
    QUERY_COURSE,
    QUERY_INSTRUCTOR,
    QUERY_ALL,
    QUERY_TIMESLOT,
    ADD_COURSE,
    UPDATE_COURSE,
    DELETE_COURSE,
    BLOCK_COURSE,
    UNBLOCK_COURSE,
    UPDATE_PROFILE,
    LIST_USERS,
    CREATE_USER,
    UPDATE_USER,
    DISABLE_USER,
    ENABLE_USER,
    DELETE_USER,
    UNKNOWN
};

#ifdef ERROR_NOT_FOUND
#undef ERROR_NOT_FOUND
#endif

enum class ResponseStatus {
    SUCCESS,
    FAILURE,
    ERROR_MALFORMED,
    ERROR_UNAUTHORIZED,
    ERROR_NOT_FOUND
};

struct Course {
    std::string code;
    std::string title;
    std::string section;
    std::string instructor;
    std::string day;
    std::string startTime;
    std::string endTime;
    std::string classroom;
    std::string must;
    std::string mustnot;
};

struct UserInfo {
    std::string username;
    std::string role;
    bool enabled = true;
};

struct Request {
    RequestType type = RequestType::UNKNOWN;
    std::string username;
    std::string password;
    std::string param1;
    std::string param2;
    std::string param3;
    Course courseData;
};

struct Response {
    ResponseStatus status = ResponseStatus::FAILURE;
    std::string message;
    std::vector<Course> courses;
    std::vector<UserInfo> users;
};

namespace Protocol {

// 8-byte header constants
constexpr uint16_t MAGIC = 0xDCA1;
constexpr uint8_t VERSION = 0x01;
constexpr uint8_t FLAG_RESPONSE = 0x01;
constexpr uint8_t FLAG_NOTIFY = 0x02;
constexpr size_t HEADER_SIZE = 8;
constexpr uint32_t MAX_PAYLOAD = 16 * 1024 * 1024;

inline void buildHeader(uint8_t header[HEADER_SIZE], uint8_t flags, uint32_t payloadLen) {
    header[0] = 0xDC;
    header[1] = 0xA1;
    header[2] = VERSION;
    header[3] = flags;
    header[4] = static_cast<uint8_t>((payloadLen >> 24) & 0xFF);
    header[5] = static_cast<uint8_t>((payloadLen >> 16) & 0xFF);
    header[6] = static_cast<uint8_t>((payloadLen >> 8) & 0xFF);
    header[7] = static_cast<uint8_t>(payloadLen & 0xFF);
}

inline bool parseHeader(const uint8_t header[HEADER_SIZE], uint8_t& flags, uint32_t& payloadLen) {
    if (header[0] != 0xDC || header[1] != 0xA1) return false;
    if (header[2] != VERSION) return false;
    flags = header[3];
    payloadLen = (static_cast<uint32_t>(header[4]) << 24) |
                 (static_cast<uint32_t>(header[5]) << 16) |
                 (static_cast<uint32_t>(header[6]) << 8) |
                 static_cast<uint32_t>(header[7]);
    if (payloadLen > MAX_PAYLOAD) return false;
    return true;
}

// Convert between internal types and protobuf

inline dcn::RequestType toProto(RequestType t) {
    switch (t) {
        case RequestType::LOGIN: return dcn::LOGIN;
        case RequestType::LOGOUT: return dcn::LOGOUT;
        case RequestType::QUERY_COURSE: return dcn::QUERY_COURSE;
        case RequestType::QUERY_INSTRUCTOR: return dcn::QUERY_INSTRUCTOR;
        case RequestType::QUERY_ALL: return dcn::QUERY_ALL;
        case RequestType::QUERY_TIMESLOT: return dcn::QUERY_TIMESLOT;
        case RequestType::ADD_COURSE: return dcn::ADD_COURSE;
        case RequestType::UPDATE_COURSE: return dcn::UPDATE_COURSE;
        case RequestType::DELETE_COURSE: return dcn::DELETE_COURSE;
        case RequestType::BLOCK_COURSE: return dcn::BLOCK_COURSE;
        case RequestType::UNBLOCK_COURSE: return dcn::UNBLOCK_COURSE;
        case RequestType::UPDATE_PROFILE: return dcn::UPDATE_PROFILE;
        case RequestType::LIST_USERS: return dcn::LIST_USERS;
        case RequestType::CREATE_USER: return dcn::CREATE_USER;
        case RequestType::UPDATE_USER: return dcn::UPDATE_USER;
        case RequestType::DISABLE_USER: return dcn::DISABLE_USER;
        case RequestType::ENABLE_USER: return dcn::ENABLE_USER;
        case RequestType::DELETE_USER: return dcn::DELETE_USER;
        default: return dcn::REQUEST_UNKNOWN;
    }
}

inline RequestType fromProto(dcn::RequestType t) {
    switch (t) {
        case dcn::LOGIN: return RequestType::LOGIN;
        case dcn::LOGOUT: return RequestType::LOGOUT;
        case dcn::QUERY_COURSE: return RequestType::QUERY_COURSE;
        case dcn::QUERY_INSTRUCTOR: return RequestType::QUERY_INSTRUCTOR;
        case dcn::QUERY_ALL: return RequestType::QUERY_ALL;
        case dcn::QUERY_TIMESLOT: return RequestType::QUERY_TIMESLOT;
        case dcn::ADD_COURSE: return RequestType::ADD_COURSE;
        case dcn::UPDATE_COURSE: return RequestType::UPDATE_COURSE;
        case dcn::DELETE_COURSE: return RequestType::DELETE_COURSE;
        case dcn::BLOCK_COURSE: return RequestType::BLOCK_COURSE;
        case dcn::UNBLOCK_COURSE: return RequestType::UNBLOCK_COURSE;
        case dcn::UPDATE_PROFILE: return RequestType::UPDATE_PROFILE;
        case dcn::LIST_USERS: return RequestType::LIST_USERS;
        case dcn::CREATE_USER: return RequestType::CREATE_USER;
        case dcn::UPDATE_USER: return RequestType::UPDATE_USER;
        case dcn::DISABLE_USER: return RequestType::DISABLE_USER;
        case dcn::ENABLE_USER: return RequestType::ENABLE_USER;
        case dcn::DELETE_USER: return RequestType::DELETE_USER;
        default: return RequestType::UNKNOWN;
    }
}

inline dcn::ResponseStatus toProtoStatus(ResponseStatus s) {
    switch (s) {
        case ResponseStatus::SUCCESS: return dcn::SUCCESS;
        case ResponseStatus::FAILURE: return dcn::FAILURE;
        case ResponseStatus::ERROR_MALFORMED: return dcn::ERROR_MALFORMED;
        case ResponseStatus::ERROR_UNAUTHORIZED: return dcn::ERROR_UNAUTHORIZED;
        case ResponseStatus::ERROR_NOT_FOUND: return dcn::ERROR_NOT_FOUND;
        default: return dcn::STATUS_UNKNOWN;
    }
}

inline ResponseStatus fromProtoStatus(dcn::ResponseStatus s) {
    switch (s) {
        case dcn::SUCCESS: return ResponseStatus::SUCCESS;
        case dcn::FAILURE: return ResponseStatus::FAILURE;
        case dcn::ERROR_MALFORMED: return ResponseStatus::ERROR_MALFORMED;
        case dcn::ERROR_UNAUTHORIZED: return ResponseStatus::ERROR_UNAUTHORIZED;
        case dcn::ERROR_NOT_FOUND: return ResponseStatus::ERROR_NOT_FOUND;
        default: return ResponseStatus::FAILURE;
    }
}

inline void toProto(const Course& c, dcn::Course* pc) {
    pc->set_code(c.code);
    pc->set_title(c.title);
    pc->set_section(c.section);
    pc->set_instructor(c.instructor);
    pc->set_day(c.day);
    pc->set_start_time(c.startTime);
    pc->set_end_time(c.endTime);
    pc->set_classroom(c.classroom);
    pc->set_must(c.must);
    pc->set_mustnot(c.mustnot);
}

inline Course fromProto(const dcn::Course& pc) {
    Course c;
    c.code = pc.code();
    c.title = pc.title();
    c.section = pc.section();
    c.instructor = pc.instructor();
    c.day = pc.day();
    c.startTime = pc.start_time();
    c.endTime = pc.end_time();
    c.classroom = pc.classroom();
    c.must = pc.must();
    c.mustnot = pc.mustnot();
    return c;
}

inline Request parseRequest(const std::vector<uint8_t>& data) {
    Request req;
    dcn::Request proto;
    if (!proto.ParseFromArray(data.data(), (int)data.size())) return req;
    req.type = fromProto(proto.type());
    req.username = proto.username();
    req.password = proto.password();
    req.param1 = proto.param1();
    req.param2 = proto.param2();
    req.param3 = proto.param3();
    if (proto.has_course_data()) {
        req.courseData = fromProto(proto.course_data());
    }
    return req;
}

inline std::vector<uint8_t> serializeResponse(const Response& resp) {
    dcn::Response proto;
    proto.set_status(toProtoStatus(resp.status));
    proto.set_message(resp.message);
    for (const auto& c : resp.courses) {
        toProto(c, proto.add_courses());
    }
    for (const auto& u : resp.users) {
        auto* pu = proto.add_users();
        pu->set_username(u.username);
        pu->set_role(u.role);
        pu->set_enabled(u.enabled);
    }
    std::vector<uint8_t> data(proto.ByteSizeLong());
    proto.SerializeToArray(data.data(), (int)data.size());
    return data;
}

inline std::vector<uint8_t> serializeNotification(const std::string& msg) {
    dcn::Response proto;
    proto.set_status(dcn::SUCCESS);
    proto.set_message(msg);
    std::vector<uint8_t> data(proto.ByteSizeLong());
    proto.SerializeToArray(data.data(), (int)data.size());
    return data;
}

}
