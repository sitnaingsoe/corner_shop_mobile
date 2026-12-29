import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Style index into the generated `xl/styles.xml` cellXfs table.
enum XlsxCellStyle {
  normal(0),
  title(1),
  header(2),
  currency(3),
  currencyBold(4),
  percent(5),
  bold(6),
  subtitle(7);

  const XlsxCellStyle(this.styleId);
  final int styleId;
}

class XlsxCell {
  const XlsxCell._({
    required this.isNumeric,
    this.text,
    this.number,
    this.style = XlsxCellStyle.normal,
  });

  const XlsxCell.text(String value, {XlsxCellStyle style = XlsxCellStyle.normal})
    : this._(isNumeric: false, text: value, style: style);

  const XlsxCell.empty({XlsxCellStyle style = XlsxCellStyle.normal})
    : this._(isNumeric: false, text: '', style: style);

  const XlsxCell.intVal(int value, {XlsxCellStyle style = XlsxCellStyle.normal})
    : this._(isNumeric: true, number: value, style: style);

  const XlsxCell.doubleVal(
    double value, {
    XlsxCellStyle style = XlsxCellStyle.normal,
  }) : this._(isNumeric: true, number: value, style: style);

  const XlsxCell.currency(int value, {bool bold = false})
    : this._(
        isNumeric: true,
        number: value,
        style: bold ? XlsxCellStyle.currencyBold : XlsxCellStyle.currency,
      );

  const XlsxCell.percent(double percentValue)
    : this._(
        isNumeric: true,
        number: percentValue,
        style: XlsxCellStyle.percent,
      );

  final bool isNumeric;
  final String? text;
  final num? number;
  final XlsxCellStyle style;
}

class XlsxSheet {
  const XlsxSheet({
    required this.name,
    required this.rows,
    this.columnWidths = const [],
  });

  final String name;
  final List<List<XlsxCell>> rows;
  final List<double> columnWidths;
}

/// Lightweight OpenXML (`.xlsx`) workbook builder with full UTF-8 Burmese support.
class XlsxWorkbookBuilder {
  const XlsxWorkbookBuilder();

  Uint8List build(List<XlsxSheet> sheets) {
    if (sheets.isEmpty) {
      throw ArgumentError('At least one worksheet is required.');
    }

    final archive = Archive();
    final sanitizedNames = _uniqueSheetNames(sheets.map((s) => s.name).toList());

    _addUtf8File(archive, '[Content_Types].xml', _contentTypesXml(sheets.length));
    _addUtf8File(archive, '_rels/.rels', _rootRelsXml());
    _addUtf8File(archive, 'xl/workbook.xml', _workbookXml(sanitizedNames));
    _addUtf8File(
      archive,
      'xl/_rels/workbook.xml.rels',
      _workbookRelsXml(sheets.length),
    );
    _addUtf8File(archive, 'xl/styles.xml', _stylesXml());

    for (var i = 0; i < sheets.length; i++) {
      _addUtf8File(
        archive,
        'xl/worksheets/sheet${i + 1}.xml',
        _worksheetXml(sheets[i]),
      );
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  void _addUtf8File(Archive archive, String path, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  List<String> _uniqueSheetNames(List<String> rawNames) {
    final used = <String>{};
    final result = <String>[];
    for (var i = 0; i < rawNames.length; i++) {
      var cleaned = rawNames[i]
          .replaceAll(RegExp(r'[\[\]\*\?\/\\:]'), ' ')
          .trim();
      if (cleaned.isEmpty) {
        cleaned = 'Sheet${i + 1}';
      }
      if (cleaned.length > 31) {
        cleaned = cleaned.substring(0, 31).trim();
      }
      var candidate = cleaned;
      var suffix = 2;
      while (!used.add(candidate.toLowerCase())) {
        final tag = ' $suffix';
        final maxLen = 31 - tag.length;
        final base = cleaned.length > maxLen
            ? cleaned.substring(0, maxLen)
            : cleaned;
        candidate = '$base$tag';
        suffix++;
      }
      result.add(candidate);
    }
    return result;
  }

  String _contentTypesXml(int sheetCount) {
    final sheetOverrides = StringBuffer();
    for (var i = 1; i <= sheetCount; i++) {
      sheetOverrides.write(
        '<Override PartName="/xl/worksheets/sheet$i.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '$sheetOverrides'
        '</Types>';
  }

  String _rootRelsXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
        'Target="xl/workbook.xml"/>'
        '</Relationships>';
  }

  String _workbookXml(List<String> sheetNames) {
    final sheetsXml = StringBuffer();
    for (var i = 0; i < sheetNames.length; i++) {
      final id = i + 1;
      sheetsXml.write(
        '<sheet name="${_escapeXml(sheetNames[i])}" sheetId="$id" r:id="rId$id"/>',
      );
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets>$sheetsXml</sheets>'
        '</workbook>';
  }

  String _workbookRelsXml(int sheetCount) {
    final rels = StringBuffer();
    for (var i = 1; i <= sheetCount; i++) {
      rels.write(
        '<Relationship Id="rId$i" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
        'Target="worksheets/sheet$i.xml"/>',
      );
    }
    final stylesId = sheetCount + 1;
    rels.write(
      '<Relationship Id="rId$stylesId" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
      'Target="styles.xml"/>',
    );
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '$rels'
        '</Relationships>';
  }

  String _stylesXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<numFmts count="2">'
        '<numFmt numFmtId="164" formatCode="#,##0"/>'
        '<numFmt numFmtId="165" formatCode="0.0&quot;%&quot;"/>'
        '</numFmts>'
        '<fonts count="5">'
        '<font><sz val="11"/><color rgb="FF0F172A"/><name val="Calibri"/></font>'
        '<font><b/><sz val="14"/><color rgb="FF0F766E"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><color rgb="FF0F172A"/><name val="Calibri"/></font>'
        '<font><sz val="10"/><color rgb="FF475569"/><name val="Calibri"/></font>'
        '</fonts>'
        '<fills count="4">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF0F766E"/><bgColor indexed="64"/></patternFill></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFF0FDFA"/><bgColor indexed="64"/></patternFill></fill>'
        '</fills>'
        '<borders count="2">'
        '<border><left/><right/><top/><bottom/><diagonal/></border>'
        '<border>'
        '<left style="thin"><color rgb="FFE2E8F0"/></left>'
        '<right style="thin"><color rgb="FFE2E8F0"/></right>'
        '<top style="thin"><color rgb="FFE2E8F0"/></top>'
        '<bottom style="thin"><color rgb="FFE2E8F0"/></bottom>'
        '<diagonal/>'
        '</border>'
        '</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="8">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
        '<xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
        '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
        '<xf numFmtId="164" fontId="3" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>'
        '<xf numFmtId="165" fontId="3" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
        '<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
        '<xf numFmtId="0" fontId="4" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
        '</cellXfs>'
        '</styleSheet>';
  }

  String _worksheetXml(XlsxSheet sheet) {
    final colsXml = StringBuffer();
    if (sheet.columnWidths.isNotEmpty) {
      colsXml.write('<cols>');
      for (var i = 0; i < sheet.columnWidths.length; i++) {
        final colIndex = i + 1;
        colsXml.write(
          '<col min="$colIndex" max="$colIndex" width="${sheet.columnWidths[i].toStringAsFixed(1)}" customWidth="1"/>',
        );
      }
      colsXml.write('</cols>');
    }

    final rowsXml = StringBuffer();
    for (var r = 0; r < sheet.rows.length; r++) {
      final rowNum = r + 1;
      final row = sheet.rows[r];
      if (row.isEmpty) {
        rowsXml.write('<row r="$rowNum"/>');
        continue;
      }
      rowsXml.write('<row r="$rowNum">');
      for (var c = 0; c < row.length; c++) {
        final cell = row[c];
        final ref = '${_columnLetter(c)}$rowNum';
        final styleAttr = cell.style.styleId == 0 ? '' : ' s="${cell.style.styleId}"';
        if (cell.isNumeric && cell.number != null) {
          rowsXml.write('<c r="$ref"$styleAttr><v>${cell.number}</v></c>');
        } else {
          final text = cell.text ?? '';
          if (text.isEmpty && styleAttr.isEmpty) {
            continue;
          }
          rowsXml.write(
            '<c r="$ref"$styleAttr t="inlineStr"><is><t xml:space="preserve">${_escapeXml(text)}</t></is></c>',
          );
        }
      }
      rowsXml.write('</row>');
    }

    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '$colsXml'
        '<sheetData>$rowsXml</sheetData>'
        '</worksheet>';
  }

  String _columnLetter(int zeroBasedIndex) {
    var index = zeroBasedIndex;
    final chars = <String>[];
    while (index >= 0) {
      chars.add(String.fromCharCode(65 + (index % 26)));
      index = (index ~/ 26) - 1;
    }
    return chars.reversed.join();
  }

  String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
