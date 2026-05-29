import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../config/app_config.dart';
import '../models/course.dart';
import '../models/dcn.pb.dart' as pb;
import '../models/protocol.dart';
import 'crypto_service.dart';

class NetworkService {
  Socket? _socket;
  final BytesBuilder _recvBuf = BytesBuilder(copy: false);
  int _recvBufLen = 0;
  Completer<Uint8List?>? _pendingResponse;

  String currentUser = '';
  String currentRole = '';
  bool get isConnected => _socket != null;

  final Set<String> blockedCourses = {};
  void Function()? onDataChanged;
  void Function()? onBlockChanged;

  Future<bool> connect(String ip, int port) async {
    disconnect();
    try {
      _socket = await Socket.connect(
        ip,
        port,
        timeout: Duration(milliseconds: AppConfig.connectTimeoutMs),
      );
      _socket!.listen(
        _onData,
        onError: (_) => _onDisconnected(),
        onDone: () => _onDisconnected(),
        cancelOnError: false,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void disconnect() {
    if (isConnected) {
      try {
        _sendRaw(Protocol.buildLogoutRequest(currentUser));
      } catch (_) {}
    }
    _pendingResponse?.complete(null);
    _pendingResponse = null;
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _recvBuf.takeBytes();
    _recvBufLen = 0;
    currentUser = '';
    currentRole = '';
    blockedCourses.clear();
  }

  Future<ServerResponse> login(String username, String password) async {
    final resp = await _sendAndReceive(
      Protocol.buildLoginRequest(username, password),
    );
    if (resp.status == ResponseStatus.success) {
      currentUser = username;
      final parts = resp.message.split('|');
      currentRole = parts.length > 1 ? parts[1] : 'student';
    }
    return resp;
  }

  Future<ServerResponse> queryByCourse(String code) =>
      _sendAndReceive(Protocol.buildQueryByCourse(code));

  Future<ServerResponse> queryByInstructor(String instructor) =>
      _sendAndReceive(Protocol.buildQueryByInstructor(instructor));

  Future<ServerResponse> queryAll() =>
      _sendAndReceive(Protocol.buildQueryAll());

  Future<ServerResponse> queryByTimeSlot(String day, String time) =>
      _sendAndReceive(Protocol.buildQueryByTimeSlot(day, time));

  Future<ServerResponse> addCourse(Course course) =>
      _sendAndReceive(Protocol.buildAddCourse(course));

  Future<ServerResponse> updateCourse(String code, String section, Course course) =>
      _sendAndReceive(Protocol.buildUpdateCourse(code, section, course));

  Future<ServerResponse> deleteCourse(String code, String section) =>
      _sendAndReceive(Protocol.buildDeleteCourse(code, section));

  Future<ServerResponse> blockCourse(String code, String section) async {
    final resp = await _sendAndReceive(Protocol.buildBlockCourse(code, section));
    if (resp.status == ResponseStatus.success) {
      blockedCourses.add('$code|$section');
    }
    return resp;
  }

  Future<ServerResponse> unblockCourse(String code, String section) async {
    final resp = await _sendAndReceive(Protocol.buildUnblockCourse(code, section));
    if (resp.status == ResponseStatus.success) {
      blockedCourses.remove('$code|$section');
    }
    return resp;
  }

  Future<ServerResponse> updateProfile(String newUsername, String newPassword) async {
    final resp = await _sendAndReceive(Protocol.buildUpdateProfile(newUsername, newPassword));
    if (resp.status == ResponseStatus.success && newUsername.isNotEmpty) {
      currentUser = newUsername;
    }
    return resp;
  }

  Future<ServerResponse> listUsers() =>
      _sendAndReceive(Protocol.buildListUsers());

  Future<ServerResponse> createUser(String username, String password, String role) =>
      _sendAndReceive(Protocol.buildCreateUser(username, password, role));

  Future<ServerResponse> updateUser(String oldUsername, String newUsername, String newPassword, String newRole) =>
      _sendAndReceive(Protocol.buildUpdateUser(oldUsername, newUsername, newPassword, newRole));

  Future<ServerResponse> _sendAndReceive(Uint8List requestProto) async {
    try {
      _pendingResponse = Completer<Uint8List?>();
      _sendRaw(requestProto);
      final raw = await _pendingResponse!.future
          .timeout(Duration(milliseconds: AppConfig.requestTimeoutMs));
      if (raw == null || raw.isEmpty) {
        return const ServerResponse(
          status: ResponseStatus.failure,
          message: 'Connection closed',
        );
      }
      return ServerResponse.parseProto(raw);
    } on TimeoutException {
      _pendingResponse = null;
      return const ServerResponse(
        status: ResponseStatus.failure,
        message: 'Request timed out (10s)',
      );
    } catch (e) {
      _pendingResponse = null;
      return ServerResponse(
        status: ResponseStatus.failure,
        message: 'Network error: $e',
      );
    }
  }

  void _sendRaw(Uint8List protobufPayload) {
    final s = _socket;
    if (s == null) throw StateError('Not connected');
    final encrypted = CryptoService.encryptRaw(protobufPayload);
    final header = Protocol.buildHeader(0x00, encrypted.length);
    s.add(header);
    s.add(encrypted);
  }

  void _onData(Uint8List data) {
    _recvBuf.add(data);
    _recvBufLen += data.length;

    final buf = _recvBuf.takeBytes();
    _recvBufLen = 0;

    int offset = 0;
    while (offset + 8 <= buf.length) {
      if (buf[offset] != 0xDC || buf[offset + 1] != 0xA1 || buf[offset + 2] != 0x01) {
        offset++;
        continue;
      }

      final flags = buf[offset + 3];
      final payloadLen = (buf[offset + 4] << 24) | (buf[offset + 5] << 16) |
                         (buf[offset + 6] << 8) | buf[offset + 7];

      final totalFrame = 8 + payloadLen;
      if (offset + totalFrame > buf.length) break;

      final payload = Uint8List.sublistView(buf, offset + 8, offset + totalFrame);
      offset += totalFrame;

      final decrypted = CryptoService.decryptRaw(payload);
      if (decrypted == null) continue;

      final isNotify = (flags & 0x02) != 0;
      if (isNotify) {
        try {
          final notifProto = pb.Response.fromBuffer(decrypted);
          if (notifProto.message.contains('BLOCK_CHANGED')) {
            onBlockChanged?.call();
          } else {
            onDataChanged?.call();
          }
        } catch (_) {
          onDataChanged?.call();
        }
      } else {
        final tcs = _pendingResponse;
        _pendingResponse = null;
        tcs?.complete(decrypted);
      }
    }

    if (offset < buf.length) {
      _recvBuf.add(Uint8List.sublistView(buf, offset));
      _recvBufLen = buf.length - offset;
    }
  }

  void _onDisconnected() {
    _pendingResponse?.complete(null);
    _pendingResponse = null;
    _socket = null;
  }
}
