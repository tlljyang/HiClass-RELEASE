import 'dart:typed_data';

import 'dcn.pb.dart' as pb;
import 'course.dart';

enum ResponseStatus { success, failure, errorMalformed, errorUnauthorized, notFound }

class UserInfo {
  final String username;
  final String role;
  const UserInfo({this.username = '', this.role = ''});
}

class ServerResponse {
  final ResponseStatus status;
  final String message;
  final List<Course> courses;
  final List<UserInfo> users;

  const ServerResponse({
    this.status = ResponseStatus.failure,
    this.message = '',
    this.courses = const [],
    this.users = const [],
  });

  static ServerResponse parseProto(Uint8List data) {
    try {
      final proto = pb.Response.fromBuffer(data);
      final status = switch (proto.status) {
        pb.ResponseStatus.SUCCESS => ResponseStatus.success,
        pb.ResponseStatus.FAILURE => ResponseStatus.failure,
        pb.ResponseStatus.ERROR_MALFORMED => ResponseStatus.errorMalformed,
        pb.ResponseStatus.ERROR_UNAUTHORIZED => ResponseStatus.errorUnauthorized,
        pb.ResponseStatus.ERROR_NOT_FOUND => ResponseStatus.notFound,
        _ => ResponseStatus.failure,
      };
      return ServerResponse(
        status: status,
        message: proto.message,
        courses: proto.courses.map(Course.fromProto).toList(),
        users: proto.users.map((u) => UserInfo(username: u.username, role: u.role)).toList(),
      );
    } catch (_) {
      return const ServerResponse();
    }
  }
}

class Protocol {
  static const int _headerSize = 8;

  static Uint8List buildHeader(int flags, int payloadLen) {
    final h = Uint8List(_headerSize);
    h[0] = 0xDC;
    h[1] = 0xA1;
    h[2] = 0x01;
    h[3] = flags;
    h[4] = (payloadLen >> 24) & 0xFF;
    h[5] = (payloadLen >> 16) & 0xFF;
    h[6] = (payloadLen >> 8) & 0xFF;
    h[7] = payloadLen & 0xFF;
    return h;
  }

  static Uint8List buildLoginRequest(String username, String password) {
    return (pb.Request()
          ..type = pb.RequestType.LOGIN
          ..username = username
          ..password = password)
        .writeToBuffer();
  }

  static Uint8List buildLogoutRequest(String username) {
    return (pb.Request()
          ..type = pb.RequestType.LOGOUT
          ..username = username)
        .writeToBuffer();
  }

  static Uint8List buildQueryByCourse(String code) {
    return (pb.Request()
          ..type = pb.RequestType.QUERY_COURSE
          ..param1 = code)
        .writeToBuffer();
  }

  static Uint8List buildQueryByInstructor(String instructor) {
    return (pb.Request()
          ..type = pb.RequestType.QUERY_INSTRUCTOR
          ..param1 = instructor)
        .writeToBuffer();
  }

  static Uint8List buildQueryAll() {
    return (pb.Request()..type = pb.RequestType.QUERY_ALL).writeToBuffer();
  }

  static Uint8List buildQueryByTimeSlot(String day, String time) {
    return (pb.Request()
          ..type = pb.RequestType.QUERY_TIMESLOT
          ..param1 = day
          ..param2 = time)
        .writeToBuffer();
  }

  static Uint8List buildAddCourse(Course course) {
    return (pb.Request()
          ..type = pb.RequestType.ADD_COURSE
          ..courseData = course.toProto())
        .writeToBuffer();
  }

  static Uint8List buildUpdateCourse(String code, String section, Course course) {
    return (pb.Request()
          ..type = pb.RequestType.UPDATE_COURSE
          ..param1 = code
          ..param2 = section
          ..courseData = course.toProto())
        .writeToBuffer();
  }

  static Uint8List buildDeleteCourse(String code, String section) {
    return (pb.Request()
          ..type = pb.RequestType.DELETE_COURSE
          ..param1 = code
          ..param2 = section)
        .writeToBuffer();
  }

  static Uint8List buildBlockCourse(String code, String section) {
    return (pb.Request()
          ..type = pb.RequestType.BLOCK_COURSE
          ..param1 = code
          ..param2 = section)
        .writeToBuffer();
  }

  static Uint8List buildUnblockCourse(String code, String section) {
    return (pb.Request()
          ..type = pb.RequestType.UNBLOCK_COURSE
          ..param1 = code
          ..param2 = section)
        .writeToBuffer();
  }

  static Uint8List buildUpdateProfile(String newUsername, String newPassword) {
    return (pb.Request()
          ..type = pb.RequestType.UPDATE_PROFILE
          ..param1 = newUsername
          ..password = newPassword)
        .writeToBuffer();
  }

  static Uint8List buildListUsers() {
    return (pb.Request()..type = pb.RequestType.LIST_USERS).writeToBuffer();
  }

  static Uint8List buildCreateUser(String username, String password, String role) {
    return (pb.Request()
          ..type = pb.RequestType.CREATE_USER
          ..username = username
          ..password = password
          ..param1 = role)
        .writeToBuffer();
  }

  static Uint8List buildUpdateUser(String oldUsername, String newUsername, String newPassword, String newRole) {
    return (pb.Request()
          ..type = pb.RequestType.UPDATE_USER
          ..param1 = oldUsername
          ..param2 = newUsername
          ..password = newPassword
          ..param3 = newRole)
        .writeToBuffer();
  }
}
