import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Reads the first worksheet of an .xlsx workbook without extra packages.
/// Uses only zip central-directory parsing plus dart:io raw zlib inflate.
class XlsxReader {
  const XlsxReader._();

  /// Largest .xlsx file (compressed) that will be read: 5 MB.
  static const int maxFileBytes = 5 * 1024 * 1024;

  /// Largest decompressed size for one zip entry (for example a sheet): 10 MB.
  static const int maxEntryBytes = 10 * 1024 * 1024;

  /// Largest total decompressed size across all entries: 20 MB.
  static const int maxTotalInflatedBytes = 20 * 1024 * 1024;

  /// Largest number of rows read from the sheet.
  static const int maxRows = 5000;

  /// Largest number of columns read from the sheet.
  static const int maxColumns = 100;

  static bool looksLikeXlsx(List<int> bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;

  static bool looksLikeLegacyXls(List<int> bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0xD0 &&
      bytes[1] == 0xCF &&
      bytes[2] == 0x11 &&
      bytes[3] == 0xE0;

  static List<List<String>> readFirstSheet(Uint8List bytes) {
    if (bytes.length > maxFileBytes) {
      throw const FormatException(
        'Excel ဖိုင်အရွယ်အစား 5 MB ထက်ကြီးနေပါသည်။ ဖိုင်ကို ခွဲ၍ ထည့်ပါ။',
      );
    }
    final zip = _ZipArchive(bytes);
    final sheetPath = zip.findSheetPath();
    if (sheetPath == null) {
      throw const FormatException('Excel sheet မတွေ့ပါ။');
    }

    final sharedStrings = <String>[];
    final sharedBytes = zip.read('xl/sharedStrings.xml');
    if (sharedBytes != null) {
      final xml = utf8.decode(sharedBytes, allowMalformed: true);
      for (final si in RegExp(r'<si\b[^>]*>([\s\S]*?)</si>').allMatches(xml)) {
        final inner = si.group(1) ?? '';
        final parts = RegExp(r'<t\b[^>]*>([\s\S]*?)</t>')
            .allMatches(inner)
            .map((m) => _unescapeXml(m.group(1) ?? ''))
            .join();
        sharedStrings.add(parts);
      }
    }

    final sheetBytes = zip.read(sheetPath);
    if (sheetBytes == null) {
      throw const FormatException('Excel sheet ဖတ်၍ မရပါ။');
    }
    final sheetXml = utf8.decode(sheetBytes, allowMalformed: true);
    final rows = <List<String>>[];

    for (final rowMatch in RegExp(
      r'<row\b[^>]*>([\s\S]*?)</row>',
    ).allMatches(sheetXml)) {
      if (rows.length >= maxRows) {
        throw const FormatException(
          'Excel ဖိုင် စာကြောင်းအရေအတွက် 5000 ထက်ကျော်နေပါသည်။ ဖိုင်ကို ခွဲ၍ ထည့်ပါ။',
        );
      }
      final rowXml = rowMatch.group(1) ?? '';
      final cells = <int, String>{};
      var nextCol = 0;
      for (final cellMatch in RegExp(
        r'<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)',
      ).allMatches(rowXml)) {
        final attrs = cellMatch.group(1) ?? '';
        final body = cellMatch.group(2) ?? '';
        final refMatch = RegExp(r'\br="([A-Z]+)\d+"').firstMatch(attrs);
        final col = refMatch != null
            ? _columnIndex(refMatch.group(1)!)
            : nextCol;
        if (col >= maxColumns) {
          throw const FormatException(
            'Excel ဖိုင် ကော်လံအရေအတွက် 100 ထက်ကျော်နေပါသည်။ ကော်လံပိုများသော ဖိုင်ကို မဖတ်နိုင်ပါ။',
          );
        }
        nextCol = col + 1;

        final typeMatch = RegExp(r'\bt="([^"]+)"').firstMatch(attrs);
        final type = typeMatch?.group(1);
        String value = '';
        if (type == 'inlineStr') {
          value = RegExp(r'<t\b[^>]*>([\s\S]*?)</t>')
              .allMatches(body)
              .map((m) => _unescapeXml(m.group(1) ?? ''))
              .join();
        } else {
          final vMatch = RegExp(r'<v\b[^>]*>([\s\S]*?)</v>').firstMatch(body);
          final raw = vMatch?.group(1) ?? '';
          if (type == 's') {
            final index = int.tryParse(raw.trim());
            if (index != null && index >= 0 && index < sharedStrings.length) {
              value = sharedStrings[index];
            }
          } else if (type == 'b') {
            value = raw.trim() == '1' ? 'TRUE' : 'FALSE';
          } else {
            value = _normalizeNumber(raw.trim());
          }
        }
        if (col >= 0) cells[col] = value;
      }
      if (cells.isEmpty) {
        rows.add(const []);
        continue;
      }
      final maxCol = cells.keys.reduce((a, b) => a > b ? a : b);
      final row = List<String>.filled(maxCol + 1, '');
      cells.forEach((col, value) {
        if (col >= 0 && col < row.length) row[col] = value;
      });
      rows.add(row);
    }
    return rows;
  }

  static String _normalizeNumber(String raw) {
    if (raw.isEmpty) return raw;
    final d = double.tryParse(raw);
    if (d == null) return raw;
    if (d == d.truncateToDouble() && d.abs() < 1e15) {
      return d.toInt().toString();
    }
    return raw;
  }

  static int _columnIndex(String letters) {
    var result = 0;
    for (final code in letters.codeUnits) {
      result = result * 26 + (code - 64);
    }
    return result - 1;
  }

  static String _unescapeXml(String text) {
    return text
        .replaceAllMapped(
          RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
        )
        .replaceAllMapped(
          RegExp(r'&#(\d+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!)),
        )
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
  }
}

class _ZipArchive {
  _ZipArchive(this._bytes) {
    _readCentralDirectory();
  }

  final Uint8List _bytes;
  final Map<String, _ZipEntry> _entries = {};
  int _totalInflated = 0;

  List<String> get names => _entries.keys.toList();

  String? findSheetPath() {
    if (_entries.containsKey('xl/worksheets/sheet1.xml')) {
      return 'xl/worksheets/sheet1.xml';
    }
    final sheets =
        _entries.keys
            .where(
              (n) => n.startsWith('xl/worksheets/sheet') && n.endsWith('.xml'),
            )
            .toList()
          ..sort();
    return sheets.isEmpty ? null : sheets.first;
  }

  Uint8List? read(String name) {
    final entry = _entries[name];
    if (entry == null) return null;
    const entryLimit = XlsxReader.maxEntryBytes;
    // Reject entries that claim a large decompressed size before inflating.
    if (entry.uncompressedSize > entryLimit) {
      throw const FormatException(
        'Excel ဖိုင်အတွင်း ဒေတာပမာဏ သတ်မှတ်ချက်ထက် ကျော်နေပါသည်။',
      );
    }
    if (entry.method == 0) {
      if (entry.compressedSize > entryLimit) {
        throw const FormatException(
          'Excel ဖိုင်အတွင်း ဒေတာပမာဏ သတ်မှတ်ချက်ထက် ကျော်နေပါသည်။',
        );
      }
      return Uint8List.sublistView(
        _bytes,
        entry.dataOffset,
        entry.dataOffset + entry.compressedSize,
      );
    }
    if (entry.method == 8) {
      final remainingTotal =
          XlsxReader.maxTotalInflatedBytes - _totalInflated;
      if (remainingTotal <= 0) {
        throw const FormatException(
          'Excel ဖိုင်အတွင်း ဒေတာပမာဏ သတ်မှတ်ချက်ထက် ကျော်နေပါသည်။',
        );
      }
      final limit = remainingTotal < entryLimit ? remainingTotal : entryLimit;
      final compressed = Uint8List.sublistView(
        _bytes,
        entry.dataOffset,
        entry.dataOffset + entry.compressedSize,
      );
      final inflated = _inflateLimited(compressed, limit);
      _totalInflated += inflated.length;
      return inflated;
    }
    throw FormatException('Zip compression ${entry.method} is not supported');
  }

  /// Inflates [compressed] in small chunks and stops as soon as the output
  /// passes [limit] bytes, so a zip bomb cannot fill the app memory.
  Uint8List _inflateLimited(Uint8List compressed, int limit) {
    final sink = _LimitedByteSink(limit);
    final input = ZLibDecoder(raw: true).startChunkedConversion(sink);
    const chunkSize = 64 * 1024;
    for (var i = 0; i < compressed.length; i += chunkSize) {
      final end = i + chunkSize < compressed.length
          ? i + chunkSize
          : compressed.length;
      input.add(Uint8List.sublistView(compressed, i, end));
    }
    input.close();
    return sink.takeBytes();
  }

  void _readCentralDirectory() {
    final data = ByteData.sublistView(_bytes);
    final len = _bytes.length;
    var eocd = -1;
    final minPos = len - 22 - 65535 < 0 ? 0 : len - 22 - 65535;
    for (var i = len - 22; i >= minPos; i--) {
      if (data.getUint32(i, Endian.little) == 0x06054B50) {
        eocd = i;
        break;
      }
    }
    if (eocd < 0) {
      throw const FormatException('ဖိုင်သည် Excel (.xlsx) ဖိုင်မဟုတ်ပါ။');
    }
    final totalEntries = data.getUint16(eocd + 10, Endian.little);
    final cdOffset = data.getUint32(eocd + 16, Endian.little);
    var pos = cdOffset;
    for (var i = 0; i < totalEntries; i++) {
      if (pos + 46 > len ||
          data.getUint32(pos, Endian.little) != 0x02014B50) {
        break;
      }
      final method = data.getUint16(pos + 10, Endian.little);
      final compressedSize = data.getUint32(pos + 20, Endian.little);
      final nameLen = data.getUint16(pos + 28, Endian.little);
      final extraLen = data.getUint16(pos + 30, Endian.little);
      final commentLen = data.getUint16(pos + 32, Endian.little);
      final uncompressedSize = data.getUint32(pos + 24, Endian.little);
      final localOffset = data.getUint32(pos + 42, Endian.little);
      final name = utf8.decode(
        Uint8List.sublistView(_bytes, pos + 46, pos + 46 + nameLen),
        allowMalformed: true,
      );
      if (localOffset + 30 <= len &&
          data.getUint32(localOffset, Endian.little) == 0x04034B50) {
        final localNameLen = data.getUint16(localOffset + 26, Endian.little);
        final localExtraLen = data.getUint16(localOffset + 28, Endian.little);
        final dataOffset = localOffset + 30 + localNameLen + localExtraLen;
        if (dataOffset + compressedSize <= len) {
          _entries[name] = _ZipEntry(
            method: method,
            compressedSize: compressedSize,
            uncompressedSize: uncompressedSize,
            dataOffset: dataOffset,
          );
        }
      }
      pos += 46 + nameLen + extraLen + commentLen;
    }
  }
}

class _ZipEntry {
  const _ZipEntry({
    required this.method,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.dataOffset,
  });

  final int method;
  final int compressedSize;
  final int uncompressedSize;
  final int dataOffset;
}

/// Collects inflated bytes and fails when the total passes [limit].
class _LimitedByteSink implements Sink<List<int>> {
  _LimitedByteSink(this.limit);

  final int limit;
  final BytesBuilder _builder = BytesBuilder(copy: false);
  int _length = 0;

  @override
  void add(List<int> chunk) {
    _length += chunk.length;
    if (_length > limit) {
      throw const FormatException(
        'Excel ဖိုင်အတွင်း ဒေတာပမာဏ သတ်မှတ်ချက်ထက် ကျော်နေပါသည်။',
      );
    }
    _builder.add(chunk);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _builder.takeBytes();
}
