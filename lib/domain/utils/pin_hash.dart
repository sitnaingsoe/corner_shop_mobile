import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 hashing for staff PINs.
///
/// Stored format: `pbkdf2_sha256:<iterations>:<salt base64>:<hash base64>`.
/// Every PIN gets its own random salt, so the same PIN gives different hashes.
/// Old `sha256:<hex>` / plain hex values are still checked for cached PINs
/// saved by older app versions.
const String pinHashScheme = 'pbkdf2_sha256';
const int pinHashIterations = 20000;
const int pinHashMaxIterations = 500000;
const int _saltLengthBytes = 16;
const int _derivedKeyLengthBytes = 32;

final Random _secureRandom = Random.secure();

/// Creates a new random salt as base64 text.
String generatePinSalt() {
  final bytes = Uint8List.fromList(
    List<int>.generate(_saltLengthBytes, (_) => _secureRandom.nextInt(256)),
  );
  return base64Encode(bytes);
}

/// Salted PBKDF2 hash of a normalized staff PIN.
String hashPin(String pin, {String? salt}) {
  final normalized = pin.trim();
  final saltText = salt ?? generatePinSalt();
  final derived = _pbkdf2(
    utf8.encode(normalized),
    base64Decode(saltText),
    pinHashIterations,
    _derivedKeyLengthBytes,
  );
  return '$pinHashScheme:$pinHashIterations:$saltText:${base64Encode(derived)}';
}

/// Returns true when [storedHash] was made with the current salted scheme.
bool isCurrentPinHash(String storedHash) =>
    storedHash.trim().startsWith('$pinHashScheme:');

/// Returns true when [pin] matches a cached PIN hash.
/// Accepts the salted `pbkdf2_sha256:...` form, and old `sha256:<hex>` or
/// plain hex values for cached PINs from older versions.
bool pinMatchesHash(String pin, String storedHash) {
  final stored = storedHash.trim();
  if (stored.isEmpty) return false;
  if (stored.startsWith('$pinHashScheme:')) {
    return _matchesPbkdf2(pin, stored);
  }
  final normalized = stored.toLowerCase();
  final expected = normalized.startsWith('sha256:')
      ? normalized.substring(7)
      : normalized;
  final actual = sha256.convert(utf8.encode(pin.trim())).toString();
  return _constantTimeEquals(utf8.encode(actual), utf8.encode(expected));
}

bool _matchesPbkdf2(String pin, String stored) {
  final parts = stored.split(':');
  if (parts.length != 4) return false;
  final iterations = int.tryParse(parts[1]);
  if (iterations == null ||
      iterations <= 0 ||
      iterations > pinHashMaxIterations) {
    return false;
  }
  final Uint8List salt;
  final Uint8List expected;
  try {
    salt = base64Decode(parts[2]);
    expected = base64Decode(parts[3]);
  } catch (_) {
    return false;
  }
  if (salt.isEmpty || expected.isEmpty) return false;
  final derived = _pbkdf2(
    utf8.encode(pin.trim()),
    salt,
    iterations,
    expected.length,
  );
  return _constantTimeEquals(derived, expected);
}

Uint8List _pbkdf2(
  List<int> password,
  List<int> salt,
  int iterations,
  int keyLength,
) {
  final hmac = Hmac(sha256, password);
  const hashLength = 32;
  final blocks = (keyLength + hashLength - 1) ~/ hashLength;
  final output = BytesBuilder(copy: false);
  for (var block = 1; block <= blocks; block++) {
    final saltBlock = Uint8List(salt.length + 4);
    saltBlock.setAll(0, salt);
    saltBlock[salt.length] = (block >> 24) & 0xff;
    saltBlock[salt.length + 1] = (block >> 16) & 0xff;
    saltBlock[salt.length + 2] = (block >> 8) & 0xff;
    saltBlock[salt.length + 3] = block & 0xff;

    var u = hmac.convert(saltBlock).bytes;
    final t = List<int>.from(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    output.add(t);
  }
  return Uint8List.fromList(output.toBytes().sublist(0, keyLength));
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
