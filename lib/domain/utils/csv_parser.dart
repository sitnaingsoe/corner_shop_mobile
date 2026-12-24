import 'dart:convert';

/// Minimal CSV/TSV parser that handles quoted fields, escaped quotes and
/// line breaks inside quoted fields.
class CsvParser {
  const CsvParser._();

  /// Decodes CSV bytes. Supports UTF-8 (with or without BOM) and UTF-16
  /// (with BOM), which Excel writes for "Unicode Text".
  static String decodeBytes(List<int> bytes) {
    if (bytes.length >= 2) {
      if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
        return _decodeUtf16(bytes.sublist(2), littleEndian: true);
      }
      if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
        return _decodeUtf16(bytes.sublist(2), littleEndian: false);
      }
    }
    var start = 0;
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      start = 3;
    }
    final text = utf8.decode(
      start == 0 ? bytes : bytes.sublist(start),
      allowMalformed: true,
    );
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  }

  static String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
    final units = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      units.add(
        littleEndian
            ? bytes[i] | (bytes[i + 1] << 8)
            : (bytes[i] << 8) | bytes[i + 1],
      );
    }
    return String.fromCharCodes(units);
  }

  /// Parses [input] into rows of cells.
  static List<List<String>> parse(String input, {String? delimiter}) {
    var text = input;
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final sep = delimiter ?? _detectDelimiter(text);

    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;

    void endField() {
      row.add(field.toString());
      field.clear();
    }

    void endRow() {
      endField();
      rows.add(row);
      row = <String>[];
    }

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
        continue;
      }
      if (ch == '"' && field.isEmpty) {
        inQuotes = true;
      } else if (ch == sep) {
        endField();
      } else if (ch == '\r') {
        if (i + 1 < text.length && text[i + 1] == '\n') i++;
        endRow();
      } else if (ch == '\n') {
        endRow();
      } else {
        field.write(ch);
      }
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      endRow();
    }
    return rows;
  }

  static String _detectDelimiter(String text) {
    final sample = StringBuffer();
    var lines = 0;
    for (final line in text.split(RegExp(r'\r?\n'))) {
      if (line.trim().isEmpty) continue;
      sample.writeln(line);
      lines++;
      if (lines >= 5) break;
    }
    final s = sample.toString();
    final counts = <String, int>{
      ',': _countOutsideQuotes(s, ','),
      ';': _countOutsideQuotes(s, ';'),
      '\t': _countOutsideQuotes(s, '\t'),
    };
    var best = ',';
    var bestCount = 0;
    counts.forEach((key, value) {
      if (value > bestCount) {
        best = key;
        bestCount = value;
      }
    });
    return best;
  }

  static int _countOutsideQuotes(String text, String target) {
    var count = 0;
    var inQuotes = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (!inQuotes && ch == target) {
        count++;
      }
    }
    return count;
  }

  /// Escapes a value for CSV output.
  static String escape(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
