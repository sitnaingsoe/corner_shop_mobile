import 'dart:convert';

/// Classification of a saved shop payment QR payload.
enum MmqrPayloadType {
  /// Valid EMVCo / MMQR payload (`000201...6304XXXX` with valid CRC-16).
  /// Supports offline dynamic amount & reference injection.
  emvcoMmqr,

  /// Proprietary / non-EMVCo static wallet QR (e.g. KBZPay Personal Receive
  /// Money QR, WavePay QR). Saved and rendered as-is without modification.
  staticWalletQr,

  /// Looks like an EMVCo / MMQR payload (`000201...`) but has malformed TLV
  /// structure or an invalid CRC-16 checksum.
  invalidEmvco,

  /// Empty or too short to be a valid QR payload.
  invalid,
}

/// A single EMVCo Merchant-Presented Mode TLV tag (`TTLLVV...`).
class EmvTlvTag {
  const EmvTlvTag({required this.id, required this.value});

  final String id;
  final String value;

  String get encoded =>
      '$id${value.length.toString().padLeft(2, '0')}$value';
}

/// Offline EMVCo / MMQR / KBZPay QR payload parser, validator, and dynamic
/// amount injector (CRC-16/CCITT-FALSE).
class EmvcoMmqrBuilder {
  const EmvcoMmqrBuilder._();

  /// ISO 4217 numeric currency code for Myanmar Kyat (MMK).
  static const String mmkCurrencyCode = '104';

  /// Parses an EMVCo TLV string into ordered tags.
  /// Returns `null` when the payload is structurally malformed.
  static List<EmvTlvTag>? parse(String rawPayload) {
    return _parseTlv(rawPayload, minLength: 12);
  }

  static List<EmvTlvTag>? _parseTlv(String rawPayload, {int minLength = 4}) {
    final payload = rawPayload.trim();
    if (payload.length < minLength) return null;

    final tags = <EmvTlvTag>[];
    var offset = 0;
    while (offset < payload.length) {
      if (offset + 4 > payload.length) return null;
      final id = payload.substring(offset, offset + 2);
      final lenRaw = payload.substring(offset + 2, offset + 4);
      final len = int.tryParse(lenRaw);
      if (len == null || len < 0) return null;
      final valueStart = offset + 4;
      final valueEnd = valueStart + len;
      if (valueEnd > payload.length) return null;
      final value = payload.substring(valueStart, valueEnd);
      tags.add(EmvTlvTag(id: id, value: value));
      offset = valueEnd;
    }
    return tags;
  }

  /// Computes standard EMVCo CRC-16/CCITT-FALSE (poly 0x1021, init 0xFFFF)
  /// over UTF-8 bytes.
  static String crc16Ccitt(String input) {
    var crc = 0xFFFF;
    for (final byte in utf8.encode(input)) {
      crc ^= (byte & 0xFF) << 8;
      for (var i = 0; i < 8; i++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  /// Classifies [rawPayload] as valid EMVCo/MMQR, static wallet QR (such as
  /// KBZPay Personal Receive Money QR), corrupted EMVCo, or invalid.
  static MmqrPayloadType classifyPayload(String rawPayload) {
    final payload = rawPayload.trim();
    if (payload.length < 6) return MmqrPayloadType.invalid;
    if (isValidPayload(payload)) return MmqrPayloadType.emvcoMmqr;
    if (payload.startsWith('000201')) return MmqrPayloadType.invalidEmvco;
    return MmqrPayloadType.staticWalletQr;
  }

  /// Returns true when [rawPayload] can be saved and shown at checkout
  /// (either a valid EMVCo/MMQR payload or a static wallet QR such as KBZPay).
  static bool isSupportedPayload(String rawPayload) {
    final type = classifyPayload(rawPayload);
    return type == MmqrPayloadType.emvcoMmqr ||
        type == MmqrPayloadType.staticWalletQr;
  }

  /// Returns true when [rawPayload] supports offline dynamic amount injection.
  static bool supportsDynamicAmount(String rawPayload) {
    return classifyPayload(rawPayload) == MmqrPayloadType.emvcoMmqr;
  }

  /// Returns true when [rawPayload] is a structurally valid EMVCo QR string
  /// with Payload Format Indicator `00` = `01` and a matching CRC-16 tag `63`.
  static bool isValidPayload(String rawPayload) {
    final payload = rawPayload.trim();
    final tags = parse(payload);
    if (tags == null || tags.length < 2) return false;
    if (tags.first.id != '00' || tags.first.value != '01') return false;
    final last = tags.last;
    if (last.id != '63' || last.value.length != 4) return false;
    final body = payload.substring(0, payload.length - 4);
    final expected = crc16Ccitt(body);
    return last.value.toUpperCase() == expected;
  }

  /// Extracts Tag `59` (Merchant Name) from a valid EMVCo payload, if present.
  static String? extractMerchantName(String rawPayload) {
    if (!isValidPayload(rawPayload)) return null;
    final tags = parse(rawPayload);
    if (tags == null) return null;
    for (final tag in tags) {
      if (tag.id == '59' && tag.value.trim().isNotEmpty) {
        return tag.value.trim();
      }
    }
    return null;
  }

  /// Builds the QR payload to display at checkout:
  /// - For valid EMVCo / MMQR payloads, injects [amountMmk] and [reference]
  ///   and recomputes CRC-16.
  /// - For static wallet QRs (e.g. KBZPay Personal QR), returns the original
  ///   payload unmodified so the wallet app scans it natively.
  static String buildCheckoutPayload({
    required String basePayload,
    required int amountMmk,
    String? reference,
  }) {
    final type = classifyPayload(basePayload);
    switch (type) {
      case MmqrPayloadType.emvcoMmqr:
        return buildDynamicPayload(
          basePayload: basePayload,
          amountMmk: amountMmk,
          reference: reference,
        );
      case MmqrPayloadType.staticWalletQr:
        return basePayload.trim();
      case MmqrPayloadType.invalidEmvco:
        throw const FormatException(
          'Invalid EMVCo / MMQR QR string (check format and CRC-16 checksum).',
        );
      case MmqrPayloadType.invalid:
        throw const FormatException('Invalid QR string.');
    }
  }

  /// Converts a shop's static MMQR / KBZPay EMVCo payload into a dynamic QR
  /// payload containing [amountMmk] (Tag `54`) and an optional ASCII
  /// [reference] (Tag `62` sub-tag `01`).
  ///
  /// Throws [FormatException] when [basePayload] is not a valid EMVCo payload.
  static String buildDynamicPayload({
    required String basePayload,
    required int amountMmk,
    String? reference,
  }) {
    final trimmed = basePayload.trim();
    if (!isValidPayload(trimmed)) {
      throw const FormatException(
        'Invalid EMVCo / MMQR QR string (check format and CRC-16 checksum).',
      );
    }

    final parsed = parse(trimmed)!;
    final withoutCrc = parsed.where((t) => t.id != '63').toList();

    final hasCurrency = withoutCrc.any((t) => t.id == '53');
    final hasAmount = withoutCrc.any((t) => t.id == '54');
    final amountValue = amountMmk > 0 ? amountMmk.toString() : null;

    final updated = <EmvTlvTag>[];
    var insertedAmount = false;
    var updatedInitiation = false;

    for (final tag in withoutCrc) {
      if (tag.id == '01') {
        // Point of Initiation Method: '12' = Dynamic QR (single use / amount set).
        updated.add(
          EmvTlvTag(id: '01', value: amountValue != null ? '12' : '11'),
        );
        updatedInitiation = true;
        continue;
      }
      if (tag.id == '53') {
        updated.add(tag);
        if (amountValue != null && !hasAmount && !insertedAmount) {
          updated.add(EmvTlvTag(id: '54', value: amountValue));
          insertedAmount = true;
        }
        continue;
      }
      if (tag.id == '54') {
        if (amountValue != null) {
          updated.add(EmvTlvTag(id: '54', value: amountValue));
          insertedAmount = true;
        }
        continue;
      }
      if (tag.id == '62') {
        final merged = _mergeReferenceIntoTag62(tag.value, reference);
        if (merged != null) {
          updated.add(EmvTlvTag(id: '62', value: merged));
        }
        continue;
      }
      updated.add(tag);
    }

    if (!updatedInitiation && updated.isNotEmpty) {
      updated.insert(
        1,
        EmvTlvTag(id: '01', value: amountValue != null ? '12' : '11'),
      );
    }
    if (!hasCurrency) {
      final insertAt = updated.indexWhere((t) => t.id.compareTo('53') > 0);
      final currencyTag = const EmvTlvTag(id: '53', value: mmkCurrencyCode);
      if (insertAt < 0) {
        updated.add(currencyTag);
      } else {
        updated.insert(insertAt, currencyTag);
      }
    }
    if (amountValue != null && !insertedAmount) {
      final currencyIndex = updated.indexWhere((t) => t.id == '53');
      final amountTag = EmvTlvTag(id: '54', value: amountValue);
      if (currencyIndex >= 0) {
        updated.insert(currencyIndex + 1, amountTag);
      } else {
        updated.add(amountTag);
      }
    }

    final cleanRef = _sanitizeReference(reference);
    if (cleanRef != null && !updated.any((t) => t.id == '62')) {
      final tag62Val = EmvTlvTag(id: '01', value: cleanRef).encoded;
      final insertAt = updated.indexWhere((t) => t.id.compareTo('62') > 0);
      final tag62 = EmvTlvTag(id: '62', value: tag62Val);
      if (insertAt < 0) {
        updated.add(tag62);
      } else {
        updated.insert(insertAt, tag62);
      }
    }

    final bodyWithoutChecksum = '${updated.map((t) => t.encoded).join()}6304';
    final crc = crc16Ccitt(bodyWithoutChecksum);
    return '$bodyWithoutChecksum$crc';
  }

  static String? _sanitizeReference(String? reference) {
    if (reference == null) return null;
    final ascii = reference
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._\-/]'), '')
        .trim();
    if (ascii.isEmpty) return null;
    return ascii.length > 25 ? ascii.substring(0, 25) : ascii;
  }

  static String? _mergeReferenceIntoTag62(String existingValue, String? ref) {
    final cleanRef = _sanitizeReference(ref);
    if (cleanRef == null) return existingValue;
    final subTags = _parseTlv(existingValue, minLength: 4);
    if (subTags == null) return existingValue;
    final merged = <EmvTlvTag>[];
    var replaced = false;
    for (final sub in subTags) {
      if (sub.id == '01') {
        merged.add(EmvTlvTag(id: '01', value: cleanRef));
        replaced = true;
      } else {
        merged.add(sub);
      }
    }
    if (!replaced) {
      merged.insert(0, EmvTlvTag(id: '01', value: cleanRef));
    }
    return merged.map((t) => t.encoded).join();
  }
}
