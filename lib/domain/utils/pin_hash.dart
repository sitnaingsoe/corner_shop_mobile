import 'dart:convert';

import 'package:crypto/crypto.dart';

/// SHA-256 hex hash of a normalized staff PIN.
String hashPin(String pin) {
  return sha256.convert(utf8.encode(pin.trim())).toString();
}

/// Returns true when [pin] matches a cached PIN hash.
/// Accepts plain hex or the `sha256:<hex>` form.
bool pinMatchesHash(String pin, String storedHash) {
  final normalized = storedHash.trim().toLowerCase();
  if (normalized.isEmpty) return false;
  final expected = normalized.startsWith('sha256:')
      ? normalized.substring(7)
      : normalized;
  return hashPin(pin) == expected;
}
