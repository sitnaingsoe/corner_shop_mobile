import 'dart:math';
import 'dart:typed_data';

/// Pure Dart RFC 9562 UUID v7 generator and validator.
class UuidGenerator {
  UuidGenerator._();

  static final Random _random = Random.secure();
  static int _lastMs = 0;
  static int _sequence = 0;

  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );

  /// Generates a time-ordered, globally unique UUID v7 string.
  static String v7() {
    var nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    if (nowMs <= _lastMs) {
      _sequence = (_sequence + 1) & 0x0FFF;
      if (_sequence == 0) {
        nowMs = _lastMs + 1;
      } else {
        nowMs = _lastMs;
      }
    } else {
      _sequence = _random.nextInt(0x1000);
    }
    _lastMs = nowMs;

    final bytes = Uint8List(16);
    // 48-bit Unix epoch milliseconds (big-endian)
    bytes[0] = (nowMs >> 40) & 0xFF;
    bytes[1] = (nowMs >> 32) & 0xFF;
    bytes[2] = (nowMs >> 24) & 0xFF;
    bytes[3] = (nowMs >> 16) & 0xFF;
    bytes[4] = (nowMs >> 8) & 0xFF;
    bytes[5] = nowMs & 0xFF;

    // 4-bit version (7) + 12-bit monotonic sequence
    bytes[6] = 0x70 | ((_sequence >> 8) & 0x0F);
    bytes[7] = _sequence & 0xFF;

    for (var i = 8; i < 16; i++) {
      bytes[i] = _random.nextInt(256);
    }
    // 2-bit variant (10xx)
    bytes[8] = (bytes[8] & 0x3F) | 0x80;

    return _formatBytes(bytes);
  }

  static bool isValidUuid(String value) => _uuidRegex.hasMatch(value.trim());

  static String _formatBytes(Uint8List bytes) {
    final buf = StringBuffer();
    for (var i = 0; i < 16; i++) {
      if (i == 4 || i == 6 || i == 8 || i == 10) {
        buf.write('-');
      }
      buf.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }
}
