// This is a generated file - do not edit.
//
// Generated from dcn.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'dcn.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'dcn.pbenum.dart';

class Course extends $pb.GeneratedMessage {
  factory Course({
    $core.String? code,
    $core.String? title,
    $core.String? section,
    $core.String? instructor,
    $core.String? day,
    $core.String? startTime,
    $core.String? endTime,
    $core.String? classroom,
    $core.String? must,
    $core.String? mustnot,
  }) {
    final result = create();
    if (code != null) result.code = code;
    if (title != null) result.title = title;
    if (section != null) result.section = section;
    if (instructor != null) result.instructor = instructor;
    if (day != null) result.day = day;
    if (startTime != null) result.startTime = startTime;
    if (endTime != null) result.endTime = endTime;
    if (classroom != null) result.classroom = classroom;
    if (must != null) result.must = must;
    if (mustnot != null) result.mustnot = mustnot;
    return result;
  }

  Course._();

  factory Course.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Course.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Course',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'dcn'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'code')
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOS(3, _omitFieldNames ? '' : 'section')
    ..aOS(4, _omitFieldNames ? '' : 'instructor')
    ..aOS(5, _omitFieldNames ? '' : 'day')
    ..aOS(6, _omitFieldNames ? '' : 'startTime')
    ..aOS(7, _omitFieldNames ? '' : 'endTime')
    ..aOS(8, _omitFieldNames ? '' : 'classroom')
    ..aOS(9, _omitFieldNames ? '' : 'must')
    ..aOS(10, _omitFieldNames ? '' : 'mustnot')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Course clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Course copyWith(void Function(Course) updates) =>
      super.copyWith((message) => updates(message as Course)) as Course;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Course create() => Course._();
  @$core.override
  Course createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Course getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Course>(create);
  static Course? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get code => $_getSZ(0);
  @$pb.TagNumber(1)
  set code($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearCode() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get section => $_getSZ(2);
  @$pb.TagNumber(3)
  set section($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSection() => $_has(2);
  @$pb.TagNumber(3)
  void clearSection() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get instructor => $_getSZ(3);
  @$pb.TagNumber(4)
  set instructor($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasInstructor() => $_has(3);
  @$pb.TagNumber(4)
  void clearInstructor() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get day => $_getSZ(4);
  @$pb.TagNumber(5)
  set day($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDay() => $_has(4);
  @$pb.TagNumber(5)
  void clearDay() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get startTime => $_getSZ(5);
  @$pb.TagNumber(6)
  set startTime($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasStartTime() => $_has(5);
  @$pb.TagNumber(6)
  void clearStartTime() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get endTime => $_getSZ(6);
  @$pb.TagNumber(7)
  set endTime($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasEndTime() => $_has(6);
  @$pb.TagNumber(7)
  void clearEndTime() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get classroom => $_getSZ(7);
  @$pb.TagNumber(8)
  set classroom($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasClassroom() => $_has(7);
  @$pb.TagNumber(8)
  void clearClassroom() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get must => $_getSZ(8);
  @$pb.TagNumber(9)
  set must($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasMust() => $_has(8);
  @$pb.TagNumber(9)
  void clearMust() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.String get mustnot => $_getSZ(9);
  @$pb.TagNumber(10)
  set mustnot($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasMustnot() => $_has(9);
  @$pb.TagNumber(10)
  void clearMustnot() => $_clearField(10);
}

class UserInfo extends $pb.GeneratedMessage {
  factory UserInfo({
    $core.String? username,
    $core.String? role,
    $core.bool? enabled,
  }) {
    final result = create();
    if (username != null) result.username = username;
    if (role != null) result.role = role;
    if (enabled != null) result.enabled = enabled;
    return result;
  }

  UserInfo._();

  factory UserInfo.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory UserInfo.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UserInfo',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'dcn'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'username')
    ..aOS(2, _omitFieldNames ? '' : 'role')
    ..aOB(3, _omitFieldNames ? '' : 'enabled')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserInfo clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UserInfo copyWith(void Function(UserInfo) updates) =>
      super.copyWith((message) => updates(message as UserInfo)) as UserInfo;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static UserInfo create() => UserInfo._();
  @$core.override
  UserInfo createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static UserInfo getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UserInfo>(create);
  static UserInfo? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get username => $_getSZ(0);
  @$pb.TagNumber(1)
  set username($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUsername() => $_has(0);
  @$pb.TagNumber(1)
  void clearUsername() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get role => $_getSZ(1);
  @$pb.TagNumber(2)
  set role($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRole() => $_has(1);
  @$pb.TagNumber(2)
  void clearRole() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get enabled => $_getBF(2);
  @$pb.TagNumber(3)
  set enabled($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEnabled() => $_has(2);
  @$pb.TagNumber(3)
  void clearEnabled() => $_clearField(3);
}

class Request extends $pb.GeneratedMessage {
  factory Request({
    RequestType? type,
    $core.String? username,
    $core.String? password,
    $core.String? param1,
    $core.String? param2,
    $core.String? param3,
    Course? courseData,
  }) {
    final result = create();
    if (type != null) result.type = type;
    if (username != null) result.username = username;
    if (password != null) result.password = password;
    if (param1 != null) result.param1 = param1;
    if (param2 != null) result.param2 = param2;
    if (param3 != null) result.param3 = param3;
    if (courseData != null) result.courseData = courseData;
    return result;
  }

  Request._();

  factory Request.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Request.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Request',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'dcn'),
      createEmptyInstance: create)
    ..aE<RequestType>(1, _omitFieldNames ? '' : 'type',
        enumValues: RequestType.values)
    ..aOS(2, _omitFieldNames ? '' : 'username')
    ..aOS(3, _omitFieldNames ? '' : 'password')
    ..aOS(4, _omitFieldNames ? '' : 'param1')
    ..aOS(5, _omitFieldNames ? '' : 'param2')
    ..aOS(6, _omitFieldNames ? '' : 'param3')
    ..aOM<Course>(7, _omitFieldNames ? '' : 'courseData',
        subBuilder: Course.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Request clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Request copyWith(void Function(Request) updates) =>
      super.copyWith((message) => updates(message as Request)) as Request;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Request create() => Request._();
  @$core.override
  Request createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Request getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Request>(create);
  static Request? _defaultInstance;

  @$pb.TagNumber(1)
  RequestType get type => $_getN(0);
  @$pb.TagNumber(1)
  set type(RequestType value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasType() => $_has(0);
  @$pb.TagNumber(1)
  void clearType() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get username => $_getSZ(1);
  @$pb.TagNumber(2)
  set username($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUsername() => $_has(1);
  @$pb.TagNumber(2)
  void clearUsername() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get password => $_getSZ(2);
  @$pb.TagNumber(3)
  set password($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPassword() => $_has(2);
  @$pb.TagNumber(3)
  void clearPassword() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get param1 => $_getSZ(3);
  @$pb.TagNumber(4)
  set param1($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasParam1() => $_has(3);
  @$pb.TagNumber(4)
  void clearParam1() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get param2 => $_getSZ(4);
  @$pb.TagNumber(5)
  set param2($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasParam2() => $_has(4);
  @$pb.TagNumber(5)
  void clearParam2() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get param3 => $_getSZ(5);
  @$pb.TagNumber(6)
  set param3($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasParam3() => $_has(5);
  @$pb.TagNumber(6)
  void clearParam3() => $_clearField(6);

  @$pb.TagNumber(7)
  Course get courseData => $_getN(6);
  @$pb.TagNumber(7)
  set courseData(Course value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasCourseData() => $_has(6);
  @$pb.TagNumber(7)
  void clearCourseData() => $_clearField(7);
  @$pb.TagNumber(7)
  Course ensureCourseData() => $_ensure(6);
}

class Response extends $pb.GeneratedMessage {
  factory Response({
    ResponseStatus? status,
    $core.String? message,
    $core.Iterable<Course>? courses,
    $core.Iterable<UserInfo>? users,
  }) {
    final result = create();
    if (status != null) result.status = status;
    if (message != null) result.message = message;
    if (courses != null) result.courses.addAll(courses);
    if (users != null) result.users.addAll(users);
    return result;
  }

  Response._();

  factory Response.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Response.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Response',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'dcn'),
      createEmptyInstance: create)
    ..aE<ResponseStatus>(1, _omitFieldNames ? '' : 'status',
        enumValues: ResponseStatus.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..pPM<Course>(3, _omitFieldNames ? '' : 'courses',
        subBuilder: Course.create)
    ..pPM<UserInfo>(4, _omitFieldNames ? '' : 'users',
        subBuilder: UserInfo.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Response clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Response copyWith(void Function(Response) updates) =>
      super.copyWith((message) => updates(message as Response)) as Response;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Response create() => Response._();
  @$core.override
  Response createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Response getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Response>(create);
  static Response? _defaultInstance;

  @$pb.TagNumber(1)
  ResponseStatus get status => $_getN(0);
  @$pb.TagNumber(1)
  set status(ResponseStatus value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasStatus() => $_has(0);
  @$pb.TagNumber(1)
  void clearStatus() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<Course> get courses => $_getList(2);

  @$pb.TagNumber(4)
  $pb.PbList<UserInfo> get users => $_getList(3);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
