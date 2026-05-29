import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../config/app_config.dart';

class CryptoService {
  static final Uint8List _key = _deriveKey();

  static Uint8List _deriveKey() {
    final params = Pbkdf2Parameters(
      Uint8List.fromList(utf8.encode(AppConfig.salt)),
      AppConfig.pbkdf2Iterations,
      AppConfig.keyLengthBits ~/ 8,
    );
    final generator = KeyDerivator('SHA-256/HMAC/PBKDF2')
      ..init(params);
    return generator.process(Uint8List.fromList(utf8.encode(AppConfig.passphrase)));
  }

  static Uint8List encryptRaw(Uint8List plaintext) {
    final random = Random.secure();
    final nonce = Uint8List(12);
    for (var i = 0; i < 12; i++) {
      nonce[i] = random.nextInt(256);
    }

    final cipher = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(
        KeyParameter(_key),
        128,
        nonce,
        Uint8List(0),
      ));

    final ctAndTag = cipher.process(plaintext);

    final output = Uint8List(12 + ctAndTag.length);
    output.setRange(0, 12, nonce);
    output.setRange(12, output.length, ctAndTag);
    return output;
  }

  static Uint8List? decryptRaw(Uint8List data) {
    try {
      if (data.length < 28) return null;

      final nonce = Uint8List.sublistView(data, 0, 12);
      final ctAndTag = Uint8List.sublistView(data, 12);

      final cipher = GCMBlockCipher(AESEngine())
        ..init(false, AEADParameters(
          KeyParameter(_key),
          128,
          nonce,
          Uint8List(0),
        ));

      return cipher.process(ctAndTag);
    } catch (_) {
      return null;
    }
  }

  // Legacy string-based methods (kept for reference)
  static String encrypt(String plaintext) {
    return base64Encode(encryptRaw(Uint8List.fromList(utf8.encode(plaintext))));
  }

  static String decrypt(String ciphertext) {
    try {
      final result = decryptRaw(base64Decode(ciphertext));
      return result != null ? utf8.decode(result) : '';
    } catch (_) {
      return '';
    }
  }
}
