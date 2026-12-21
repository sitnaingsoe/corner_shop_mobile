import '../entities/pos_enums.dart';
import '../errors/pos_failure.dart';

/// Pure-Dart barcode generator & bar-module encoder for EAN-13 and Code 128B.
class BarcodeEncoder {
  const BarcodeEncoder();

  /// Generates a valid internal GS1 EAN-13 code (prefix `200`) from an integer seed.
  static String generateInternalEan13(int sequence) {
    final body = sequence
        .abs()
        .remainder(1000000000)
        .toString()
        .padLeft(9, '0');
    final twelve = '200$body';
    return '$twelve${computeEan13CheckDigit(twelve)}';
  }

  /// Generates a unique internal EAN-13 not present in [existingBarcodes].
  static String generateUniqueInternalEan13(Iterable<String> existingBarcodes) {
    final used = existingBarcodes.map((b) => b.trim()).toSet();
    var seq = used.length + 100001;
    while (true) {
      final candidate = generateInternalEan13(seq);
      if (!used.contains(candidate)) {
        return candidate;
      }
      seq++;
    }
  }

  static int computeEan13CheckDigit(String twelveDigits) {
    if (!RegExp(r'^\d{12}$').hasMatch(twelveDigits)) {
      throw const PosException('EAN-13 အတွက် ဂဏန်း ၁၂ လုံး လိုအပ်ပါသည်။');
    }
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      final digit = twelveDigits.codeUnitAt(i) - 48;
      sum += (i % 2 == 0) ? digit : digit * 3;
    }
    return (10 - (sum % 10)) % 10;
  }

  static bool isValidEan13(String code) {
    final clean = code.trim();
    if (!RegExp(r'^\d{13}$').hasMatch(clean)) return false;
    final expected = computeEan13CheckDigit(clean.substring(0, 12));
    return (clean.codeUnitAt(12) - 48) == expected;
  }

  /// Normalizes a 12-digit or 13-digit numeric string into a valid 13-digit EAN-13.
  static String normalizeEan13(String raw) {
    final clean = raw.trim();
    if (RegExp(r'^\d{12}$').hasMatch(clean)) {
      return '$clean${computeEan13CheckDigit(clean)}';
    }
    if (RegExp(r'^\d{13}$').hasMatch(clean) && isValidEan13(clean)) {
      return clean;
    }
    throw const PosException(
      'EAN-13 သည် ဂဏန်း ၁၂ လုံး သို့မဟုတ် Checksum မှန်ကန်သော ၁၃ လုံး ဖြစ်ရပါမည်။',
    );
  }

  /// Encodes [code] into a list of bar/space modules (`true` = black bar).
  static List<bool> encode({
    required String code,
    required BarcodeSymbology symbology,
  }) {
    return switch (symbology) {
      BarcodeSymbology.ean13 => encodeEan13(code),
      BarcodeSymbology.code128 => encodeCode128B(code),
    };
  }

  static const _eanL = [
    '0001101',
    '0011001',
    '0010011',
    '0111101',
    '0100011',
    '0110001',
    '0101111',
    '0111011',
    '0110111',
    '0001011',
  ];

  static const _eanG = [
    '0100111',
    '0110011',
    '0011011',
    '0100001',
    '0011101',
    '0111001',
    '0000101',
    '0010001',
    '0001001',
    '0010111',
  ];

  static const _eanR = [
    '1110010',
    '1100110',
    '1101100',
    '1000010',
    '1011100',
    '1001110',
    '1010000',
    '1000100',
    '1001000',
    '1110100',
  ];

  static const _eanParity = [
    'LLLLLL',
    'LLGLGG',
    'LLGGLG',
    'LLGGGL',
    'LGLLGG',
    'LGGLLG',
    'LGGGLL',
    'LGLGLG',
    'LGLGGL',
    'LGGLGL',
  ];

  /// Encodes a 12- or 13-digit EAN-13 string into 95 modules.
  static List<bool> encodeEan13(String raw) {
    final normalized = normalizeEan13(raw);
    final digits = normalized.codeUnits.map((c) => c - 48).toList();
    final parity = _eanParity[digits[0]];

    final buffer = StringBuffer('101'); // Left guard
    for (var i = 0; i < 6; i++) {
      final d = digits[i + 1];
      buffer.write(parity[i] == 'L' ? _eanL[d] : _eanG[d]);
    }
    buffer.write('01010'); // Center guard
    for (var i = 7; i < 13; i++) {
      buffer.write(_eanR[digits[i]]);
    }
    buffer.write('101'); // Right guard

    return buffer.toString().codeUnits.map((c) => c == 49).toList();
  }

  /// Standard Code 128 symbol bit-patterns (11 modules each for codes 0..105, 13 for Stop 106).
  static const List<String> _code128Patterns = [
    '11011001100',
    '11001101100',
    '11001100110',
    '10010011000',
    '10010001100',
    '10001001100',
    '10011001000',
    '10011000100',
    '10001100100',
    '11001001000',
    '11001000100',
    '11000100100',
    '10110011100',
    '10011011100',
    '10011001110',
    '10111001100',
    '10011101100',
    '10011100110',
    '11001110010',
    '11001011100',
    '11001001110',
    '11011100100',
    '11001110100',
    '11101101110',
    '11101001100',
    '11100101100',
    '11100100110',
    '11101100100',
    '11100110100',
    '11100110010',
    '11011011000',
    '11011000110',
    '11000110110',
    '10100011000',
    '10001011000',
    '10001000110',
    '10110001000',
    '10001101000',
    '10001100010',
    '11010001000',
    '11000101000',
    '11000100010',
    '10110111000',
    '10110001110',
    '10001101110',
    '10111011000',
    '10111000110',
    '10001110110',
    '11101110110',
    '11010001110',
    '11000101110',
    '11011101000',
    '11011100010',
    '11011101110',
    '11101011000',
    '11101000110',
    '11100010110',
    '11101101000',
    '11101100010',
    '11100011010',
    '11101111010',
    '11001000010',
    '11110001010',
    '10100110000',
    '10100001100',
    '10010110000',
    '10010000110',
    '10000101100',
    '10000100110',
    '10110010000',
    '10110000100',
    '10011010000',
    '10011000010',
    '10000110100',
    '10000110010',
    '11000010010',
    '11001010000',
    '11110111010',
    '11000010100',
    '10001111010',
    '10100111100',
    '10010111100',
    '10010011110',
    '10111100100',
    '10011110100',
    '10011110010',
    '11110100100',
    '11110010100',
    '11110010010',
    '11011011110',
    '11011110110',
    '11110110110',
    '10101111000',
    '10100011110',
    '10001011110',
    '10111101000',
    '10111100010',
    '11110101000',
    '11110100010',
    '10111011110',
    '10111101110',
    '11101011110',
    '11110101110',
    '11010000100',
    '11010010000',
    '11010011100',
    '1100011101011',
  ];

  /// Encodes printable ASCII [raw] using Code 128 Set B into bar/space modules.
  static List<bool> encodeCode128B(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      throw const PosException('Barcode စာသား ထည့်သွင်းပါ။');
    }

    const startCodeB = 104;
    const stopCode = 106;
    var checksum = startCodeB;
    final buffer = StringBuffer(_code128Patterns[startCodeB]);

    for (var i = 0; i < text.length; i++) {
      final ascii = text.codeUnitAt(i);
      if (ascii < 32 || ascii > 126) {
        throw const PosException(
          'Code 128 Barcode တွင် English စာလုံးနှင့် ဂဏန်းများသာ အသုံးပြုနိုင်ပါသည်။',
        );
      }
      final symbolValue = ascii - 32;
      checksum += (i + 1) * symbolValue;
      buffer.write(_code128Patterns[symbolValue]);
    }

    final checkSymbol = checksum % 103;
    buffer.write(_code128Patterns[checkSymbol]);
    buffer.write(_code128Patterns[stopCode]);

    return buffer.toString().codeUnits.map((c) => c == 49).toList();
  }
}
