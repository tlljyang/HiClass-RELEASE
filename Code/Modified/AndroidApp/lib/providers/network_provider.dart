import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/network_service.dart';

final networkServiceProvider = Provider((ref) {
  final service = NetworkService();
  ref.onDispose(() => service.disconnect());
  return service;
});

final connectionProvider = StateNotifierProvider<ConnectionNotifier, AsyncValue<bool>>((ref) {
  return ConnectionNotifier(ref.watch(networkServiceProvider));
});

class ConnectionNotifier extends StateNotifier<AsyncValue<bool>> {
  final NetworkService _network;
  ConnectionNotifier(this._network) : super(const AsyncData(false));

  Future<bool> connect(String ip, int port) async {
    state = const AsyncLoading();
    try {
      final ok = await _network.connect(ip, port);
      state = AsyncData(ok);
      return ok;
    } catch (e, st) {
      state = AsyncError(e, st);
      return false;
    }
  }

  void disconnect() {
    _network.disconnect();
    state = const AsyncData(false);
  }
}

final currentUserProvider = StateProvider<String>((ref) => '');
final currentRoleProvider = StateProvider<String>((ref) => '');
final statusMessageProvider = StateProvider<String>((ref) => '');
