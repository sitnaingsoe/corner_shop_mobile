import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:pointycastle/export.dart' as pc;

import '../../domain/errors/pos_failure.dart';

/// Encrypted backup envelope.
///
/// Format: `CSBAK1.<iterations>.<salt>.<iv>.<ciphertext>.<mac>`
/// - Key material: PBKDF2-HMAC-SHA256 (64 bytes: 32 AES key + 32 HMAC key)
/// - Encryption: AES-256-CBC with PKCS7 padding
/// - Integrity: HMAC-SHA256 over header + ciphertext (encrypt-then-MAC)
class BackupCipher {
  static const _prefix = 'CSBAK1';
  static const _iterations = 20000;
  static const _saltLength = 16;
  static const _ivLength = 16;

  static String encrypt(String plainText, String password) {
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(_saltLength, (_) => random.nextInt(256)),
    );
    final ivBytes = Uint8List.fromList(
      List<int>.generate(_ivLength, (_) => random.nextInt(256)),
    );
    final keys = _deriveKeys(password, salt, _iterations);
    final encKey = enc.Key(Uint8List.sublistView(keys, 0, 32));
    final macKey = Uint8List.sublistView(keys, 32, 64);

    final encrypter = enc.Encrypter(
      enc.AES(encKey, mode: enc.AESMode.cbc, padding: 'PKCS7'),
    );
    final encrypted = encrypter.encrypt(plainText, iv: enc.IV(ivBytes));
    final cipherText = encrypted.bytes;

    final header =
        '$_prefix.$_iterations.${base64.encode(salt)}.${base64.encode(ivBytes)}.${base64.encode(cipherText)}';
    final mac = Hmac(sha256, macKey).convert(utf8.encode(header)).bytes;
    return '$header.${base64.encode(mac)}';
  }

  static String decrypt(String backupText, String password) {
    try {
      final parts = backupText.trim().split('.');
      if (parts.length != 6 || parts[0] != _prefix) {
        throw const FormatException('Invalid backup header');
      }
      final iterations = int.parse(parts[1]);
      final salt = base64.decode(parts[2]);
      final ivBytes = base64.decode(parts[3]);
      final cipherText = base64.decode(parts[4]);
      final macBytes = base64.decode(parts[5]);
      if (iterations <= 0 ||
          iterations > 1000000 ||
          ivBytes.length != _ivLength) {
        throw const FormatException('Invalid backup parameters');
      }

      final keys = _deriveKeys(password, Uint8List.fromList(salt), iterations);
      final encKey = enc.Key(Uint8List.sublistView(keys, 0, 32));
      final macKey = Uint8List.sublistView(keys, 32, 64);
      final header = parts.sublist(0, 5).join('.');
      final expectedMac = Hmac(
        sha256,
        macKey,
      ).convert(utf8.encode(header)).bytes;
      if (!_constantTimeEquals(expectedMac, macBytes)) {
        throw const FormatException('Backup integrity check failed');
      }

      final encrypter = enc.Encrypter(
        enc.AES(encKey, mode: enc.AESMode.cbc, padding: 'PKCS7'),
      );
      return encrypter.decrypt(enc.Encrypted(cipherText), iv: enc.IV(ivBytes));
    } on PosException {
      rethrow;
    } catch (_) {
      throw const PosException(
        'Backup ဖိုင် သို့မဟုတ် စကားဝှက် မှားယွင်းနေပါသည်။',
      );
    }
  }

  static Uint8List _deriveKeys(
    String password,
    Uint8List salt,
    int iterations,
  ) {
    final derivator = pc.PBKDF2KeyDerivator(pc.HMac(pc.SHA256Digest(), 64));
    derivator.init(pc.Pbkdf2Parameters(salt, iterations, 64));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
