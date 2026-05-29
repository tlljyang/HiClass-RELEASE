// This is a generated file - do not edit.
//
// Generated from dcn.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use requestTypeDescriptor instead')
const RequestType$json = {
  '1': 'RequestType',
  '2': [
    {'1': 'REQUEST_UNKNOWN', '2': 0},
    {'1': 'LOGIN', '2': 1},
    {'1': 'LOGOUT', '2': 2},
    {'1': 'QUERY_COURSE', '2': 3},
    {'1': 'QUERY_INSTRUCTOR', '2': 4},
    {'1': 'QUERY_ALL', '2': 5},
    {'1': 'QUERY_TIMESLOT', '2': 6},
    {'1': 'ADD_COURSE', '2': 7},
    {'1': 'UPDATE_COURSE', '2': 8},
    {'1': 'DELETE_COURSE', '2': 9},
    {'1': 'BLOCK_COURSE', '2': 10},
    {'1': 'UNBLOCK_COURSE', '2': 11},
    {'1': 'UPDATE_PROFILE', '2': 12},
    {'1': 'LIST_USERS', '2': 13},
    {'1': 'CREATE_USER', '2': 14},
    {'1': 'UPDATE_USER', '2': 15},
    {'1': 'DISABLE_USER', '2': 16},
    {'1': 'ENABLE_USER', '2': 17},
    {'1': 'DELETE_USER', '2': 18},
  ],
};

/// Descriptor for `RequestType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List requestTypeDescriptor = $convert.base64Decode(
    'CgtSZXF1ZXN0VHlwZRITCg9SRVFVRVNUX1VOS05PV04QABIJCgVMT0dJThABEgoKBkxPR09VVB'
    'ACEhAKDFFVRVJZX0NPVVJTRRADEhQKEFFVRVJZX0lOU1RSVUNUT1IQBBINCglRVUVSWV9BTEwQ'
    'BRISCg5RVUVSWV9USU1FU0xPVBAGEg4KCkFERF9DT1VSU0UQBxIRCg1VUERBVEVfQ09VUlNFEA'
    'gSEQoNREVMRVRFX0NPVVJTRRAJEhAKDEJMT0NLX0NPVVJTRRAKEhIKDlVOQkxPQ0tfQ09VUlNF'
    'EAsSEgoOVVBEQVRFX1BST0ZJTEUQDBIOCgpMSVNUX1VTRVJTEA0SDwoLQ1JFQVRFX1VTRVIQDh'
    'IPCgtVUERBVEVfVVNFUhAPEhAKDERJU0FCTEVfVVNFUhAQEg8KC0VOQUJMRV9VU0VSEBESDwoL'
    'REVMRVRFX1VTRVIQEg==');

@$core.Deprecated('Use responseStatusDescriptor instead')
const ResponseStatus$json = {
  '1': 'ResponseStatus',
  '2': [
    {'1': 'STATUS_UNKNOWN', '2': 0},
    {'1': 'SUCCESS', '2': 1},
    {'1': 'FAILURE', '2': 2},
    {'1': 'ERROR_MALFORMED', '2': 3},
    {'1': 'ERROR_UNAUTHORIZED', '2': 4},
    {'1': 'ERROR_NOT_FOUND', '2': 5},
  ],
};

/// Descriptor for `ResponseStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List responseStatusDescriptor = $convert.base64Decode(
    'Cg5SZXNwb25zZVN0YXR1cxISCg5TVEFUVVNfVU5LTk9XThAAEgsKB1NVQ0NFU1MQARILCgdGQU'
    'lMVVJFEAISEwoPRVJST1JfTUFMRk9STUVEEAMSFgoSRVJST1JfVU5BVVRIT1JJWkVEEAQSEwoP'
    'RVJST1JfTk9UX0ZPVU5EEAU=');

@$core.Deprecated('Use courseDescriptor instead')
const Course$json = {
  '1': 'Course',
  '2': [
    {'1': 'code', '3': 1, '4': 1, '5': 9, '10': 'code'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {'1': 'section', '3': 3, '4': 1, '5': 9, '10': 'section'},
    {'1': 'instructor', '3': 4, '4': 1, '5': 9, '10': 'instructor'},
    {'1': 'day', '3': 5, '4': 1, '5': 9, '10': 'day'},
    {'1': 'start_time', '3': 6, '4': 1, '5': 9, '10': 'startTime'},
    {'1': 'end_time', '3': 7, '4': 1, '5': 9, '10': 'endTime'},
    {'1': 'classroom', '3': 8, '4': 1, '5': 9, '10': 'classroom'},
    {'1': 'must', '3': 9, '4': 1, '5': 9, '10': 'must'},
    {'1': 'mustnot', '3': 10, '4': 1, '5': 9, '10': 'mustnot'},
  ],
};

/// Descriptor for `Course`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List courseDescriptor = $convert.base64Decode(
    'CgZDb3Vyc2USEgoEY29kZRgBIAEoCVIEY29kZRIUCgV0aXRsZRgCIAEoCVIFdGl0bGUSGAoHc2'
    'VjdGlvbhgDIAEoCVIHc2VjdGlvbhIeCgppbnN0cnVjdG9yGAQgASgJUgppbnN0cnVjdG9yEhAK'
    'A2RheRgFIAEoCVIDZGF5Eh0KCnN0YXJ0X3RpbWUYBiABKAlSCXN0YXJ0VGltZRIZCghlbmRfdG'
    'ltZRgHIAEoCVIHZW5kVGltZRIcCgljbGFzc3Jvb20YCCABKAlSCWNsYXNzcm9vbRISCgRtdXN0'
    'GAkgASgJUgRtdXN0EhgKB211c3Rub3QYCiABKAlSB211c3Rub3Q=');

@$core.Deprecated('Use userInfoDescriptor instead')
const UserInfo$json = {
  '1': 'UserInfo',
  '2': [
    {'1': 'username', '3': 1, '4': 1, '5': 9, '10': 'username'},
    {'1': 'role', '3': 2, '4': 1, '5': 9, '10': 'role'},
    {'1': 'enabled', '3': 3, '4': 1, '5': 8, '10': 'enabled'},
  ],
};

/// Descriptor for `UserInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List userInfoDescriptor = $convert.base64Decode(
    'CghVc2VySW5mbxIaCgh1c2VybmFtZRgBIAEoCVIIdXNlcm5hbWUSEgoEcm9sZRgCIAEoCVIEcm'
    '9sZRIYCgdlbmFibGVkGAMgASgIUgdlbmFibGVk');

@$core.Deprecated('Use requestDescriptor instead')
const Request$json = {
  '1': 'Request',
  '2': [
    {
      '1': 'type',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dcn.RequestType',
      '10': 'type'
    },
    {'1': 'username', '3': 2, '4': 1, '5': 9, '10': 'username'},
    {'1': 'password', '3': 3, '4': 1, '5': 9, '10': 'password'},
    {'1': 'param1', '3': 4, '4': 1, '5': 9, '10': 'param1'},
    {'1': 'param2', '3': 5, '4': 1, '5': 9, '10': 'param2'},
    {'1': 'param3', '3': 6, '4': 1, '5': 9, '10': 'param3'},
    {
      '1': 'course_data',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.dcn.Course',
      '10': 'courseData'
    },
  ],
};

/// Descriptor for `Request`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List requestDescriptor = $convert.base64Decode(
    'CgdSZXF1ZXN0EiQKBHR5cGUYASABKA4yEC5kY24uUmVxdWVzdFR5cGVSBHR5cGUSGgoIdXNlcm'
    '5hbWUYAiABKAlSCHVzZXJuYW1lEhoKCHBhc3N3b3JkGAMgASgJUghwYXNzd29yZBIWCgZwYXJh'
    'bTEYBCABKAlSBnBhcmFtMRIWCgZwYXJhbTIYBSABKAlSBnBhcmFtMhIWCgZwYXJhbTMYBiABKA'
    'lSBnBhcmFtMxIsCgtjb3Vyc2VfZGF0YRgHIAEoCzILLmRjbi5Db3Vyc2VSCmNvdXJzZURhdGE=');

@$core.Deprecated('Use responseDescriptor instead')
const Response$json = {
  '1': 'Response',
  '2': [
    {
      '1': 'status',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dcn.ResponseStatus',
      '10': 'status'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {
      '1': 'courses',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.dcn.Course',
      '10': 'courses'
    },
    {
      '1': 'users',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.dcn.UserInfo',
      '10': 'users'
    },
  ],
};

/// Descriptor for `Response`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List responseDescriptor = $convert.base64Decode(
    'CghSZXNwb25zZRIrCgZzdGF0dXMYASABKA4yEy5kY24uUmVzcG9uc2VTdGF0dXNSBnN0YXR1cx'
    'IYCgdtZXNzYWdlGAIgASgJUgdtZXNzYWdlEiUKB2NvdXJzZXMYAyADKAsyCy5kY24uQ291cnNl'
    'Ugdjb3Vyc2VzEiMKBXVzZXJzGAQgAygLMg0uZGNuLlVzZXJJbmZvUgV1c2Vycw==');
