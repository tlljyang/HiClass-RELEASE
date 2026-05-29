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

class RequestType extends $pb.ProtobufEnum {
  static const RequestType REQUEST_UNKNOWN =
      RequestType._(0, _omitEnumNames ? '' : 'REQUEST_UNKNOWN');
  static const RequestType LOGIN =
      RequestType._(1, _omitEnumNames ? '' : 'LOGIN');
  static const RequestType LOGOUT =
      RequestType._(2, _omitEnumNames ? '' : 'LOGOUT');
  static const RequestType QUERY_COURSE =
      RequestType._(3, _omitEnumNames ? '' : 'QUERY_COURSE');
  static const RequestType QUERY_INSTRUCTOR =
      RequestType._(4, _omitEnumNames ? '' : 'QUERY_INSTRUCTOR');
  static const RequestType QUERY_ALL =
      RequestType._(5, _omitEnumNames ? '' : 'QUERY_ALL');
  static const RequestType QUERY_TIMESLOT =
      RequestType._(6, _omitEnumNames ? '' : 'QUERY_TIMESLOT');
  static const RequestType ADD_COURSE =
      RequestType._(7, _omitEnumNames ? '' : 'ADD_COURSE');
  static const RequestType UPDATE_COURSE =
      RequestType._(8, _omitEnumNames ? '' : 'UPDATE_COURSE');
  static const RequestType DELETE_COURSE =
      RequestType._(9, _omitEnumNames ? '' : 'DELETE_COURSE');
  static const RequestType BLOCK_COURSE =
      RequestType._(10, _omitEnumNames ? '' : 'BLOCK_COURSE');
  static const RequestType UNBLOCK_COURSE =
      RequestType._(11, _omitEnumNames ? '' : 'UNBLOCK_COURSE');
  static const RequestType UPDATE_PROFILE =
      RequestType._(12, _omitEnumNames ? '' : 'UPDATE_PROFILE');
  static const RequestType LIST_USERS =
      RequestType._(13, _omitEnumNames ? '' : 'LIST_USERS');
  static const RequestType CREATE_USER =
      RequestType._(14, _omitEnumNames ? '' : 'CREATE_USER');
  static const RequestType UPDATE_USER =
      RequestType._(15, _omitEnumNames ? '' : 'UPDATE_USER');
  static const RequestType DISABLE_USER =
      RequestType._(16, _omitEnumNames ? '' : 'DISABLE_USER');
  static const RequestType ENABLE_USER =
      RequestType._(17, _omitEnumNames ? '' : 'ENABLE_USER');
  static const RequestType DELETE_USER =
      RequestType._(18, _omitEnumNames ? '' : 'DELETE_USER');

  static const $core.List<RequestType> values = <RequestType>[
    REQUEST_UNKNOWN,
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
  ];

  static final $core.List<RequestType?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 18);
  static RequestType? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RequestType._(super.value, super.name);
}

class ResponseStatus extends $pb.ProtobufEnum {
  static const ResponseStatus STATUS_UNKNOWN =
      ResponseStatus._(0, _omitEnumNames ? '' : 'STATUS_UNKNOWN');
  static const ResponseStatus SUCCESS =
      ResponseStatus._(1, _omitEnumNames ? '' : 'SUCCESS');
  static const ResponseStatus FAILURE =
      ResponseStatus._(2, _omitEnumNames ? '' : 'FAILURE');
  static const ResponseStatus ERROR_MALFORMED =
      ResponseStatus._(3, _omitEnumNames ? '' : 'ERROR_MALFORMED');
  static const ResponseStatus ERROR_UNAUTHORIZED =
      ResponseStatus._(4, _omitEnumNames ? '' : 'ERROR_UNAUTHORIZED');
  static const ResponseStatus ERROR_NOT_FOUND =
      ResponseStatus._(5, _omitEnumNames ? '' : 'ERROR_NOT_FOUND');

  static const $core.List<ResponseStatus> values = <ResponseStatus>[
    STATUS_UNKNOWN,
    SUCCESS,
    FAILURE,
    ERROR_MALFORMED,
    ERROR_UNAUTHORIZED,
    ERROR_NOT_FOUND,
  ];

  static final $core.List<ResponseStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static ResponseStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ResponseStatus._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
