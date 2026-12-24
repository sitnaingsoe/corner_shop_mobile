// ignore_for_file: valid_regexps

import 'csv_parser.dart';

/// One validated product row ready to import.
class ProductImportRow {
  const ProductImportRow({
    required this.rowNumber,
    required this.name,
    required this.sku,
    required this.baseUnitName,
    required this.retailPrice,
    this.barcode,
    this.categoryName,
    this.wholesalePrice,
    this.costPrice = 0,
    this.initialStock = 0,
    this.lowStockThreshold = 5,
  });

  final int rowNumber;
  final String name;
  final String sku;
  final String? barcode;
  final String? categoryName;
  final String baseUnitName;
  final int retailPrice;
  final int? wholesalePrice;
  final int costPrice;
  final double initialStock;
  final double lowStockThreshold;
}

class ProductImportIssue {
  const ProductImportIssue(this.rowNumber, this.message);

  final int rowNumber;
  final String message;
}

class ProductImportParseResult {
  const ProductImportParseResult({
    this.rows = const [],
    this.issues = const [],
  });

  final List<ProductImportRow> rows;
  final List<ProductImportIssue> issues;
}

/// Parses CSV / Excel tables into product rows.
/// Supports Burmese and English column headers.
class ProductImportParser {
  const ProductImportParser._();

  static const String _name = 'name';
  static const String _sku = 'sku';
  static const String _barcode = 'barcode';
  static const String _category = 'category';
  static const String _unit = 'unit';
  static const String _retail = 'retail';
  static const String _wholesale = 'wholesale';
  static const String _cost = 'cost';
  static const String _stock = 'stock';
  static const String _threshold = 'threshold';

  static final Map<String, String> _aliases = _buildAliases();

  static Map<String, String> _buildAliases() {
    final map = <String, String>{};
    void add(String field, List<String> names) {
      for (final n in names) {
        map[_normalizeHeader(n)] = field;
      }
    }

    add(_name, [
      'name',
      'productname',
      'itemname',
      'product',
      'အမည်',
      'ပစ္စည်းအမည်',
      'ကုန်ပစ္စည်းအမည်',
      'ပစ္စည်း',
    ]);
    add(_sku, [
      'sku',
      'code',
      'productcode',
      'itemcode',
      'ကုဒ်',
      'skuကုဒ်',
      'ပစ္စည်းကုဒ်',
    ]);
    add(_barcode, ['barcode', 'ean', 'ဘားကုဒ်', 'ဘားကုဒ်နံပါတ်']);
    add(_category, ['category', 'group', 'အမျိုးအစား', 'အုပ်စု']);
    add(_unit, ['unit', 'baseunit', 'ယူနစ်', 'အခြေခံယူနစ်', 'အခြေခံယူနစ် ']);
    add(_retail, [
      'retailprice',
      'price',
      'sellingprice',
      'လက်လီဈေး',
      'ဈေး',
      'ရောင်းဈေး',
      'ဈေးနှုန်း',
    ]);
    add(_wholesale, ['wholesaleprice', 'လက်ကားဈေး']);
    add(_cost, ['costprice', 'cost', 'အရင်းဈေး', 'အရင်း', 'ကုန်ကျစရိတ်']);
    add(_stock, [
      'stock',
      'initialstock',
      'qty',
      'quantity',
      'လက်ကျန်',
      'အရေအတွက်',
      'လက်ကျန်အရေအတွက်',
      'stockအရေအတွက်',
    ]);
    add(_threshold, [
      'lowstockthreshold',
      'lowstock',
      'minstock',
      'သတိပေးအဆင့်',
      'လက်ကျန်နည်းသတိပေးအဆင့်',
      'stockနည်းသတိပေးအဆင့်',
    ]);
    return map;
  }

  static String _normalizeHeader(String header) {
    return header
        .replaceAll('\uFEFF', '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_\-*.:()\[\]]'), '');
  }

  static ProductImportParseResult parseTable(List<List<String>> table) {
    final issues = <ProductImportIssue>[];
    final rows = <ProductImportRow>[];

    // Find the header row (first row containing a name column).
    var headerRowIndex = -1;
    var columns = <String, int>{};
    for (var r = 0; r < table.length && r < 10; r++) {
      final map = <String, int>{};
      final cells = table[r];
      for (var c = 0; c < cells.length; c++) {
        final field = _aliases[_normalizeHeader(cells[c])];
        if (field != null && !map.containsKey(field)) {
          map[field] = c;
        }
      }
      if (map.containsKey(_name)) {
        headerRowIndex = r;
        columns = map;
        break;
      }
    }

    if (headerRowIndex < 0) {
      return const ProductImportParseResult(
        issues: [
          ProductImportIssue(
            1,
            'ပစ္စည်းအမည် (name / အမည်) ကော်လံ မတွေ့ပါ။ Template ကို အသုံးပြုပါ။',
          ),
        ],
      );
    }

    String cellAt(List<String> cells, String field) {
      final index = columns[field];
      if (index == null || index < 0 || index >= cells.length) return '';
      return cells[index].trim();
    }

    final seenSkus = <String>{};
    final seenBarcodes = <String>{};

    for (var r = headerRowIndex + 1; r < table.length; r++) {
      final cells = table[r];
      final rowNumber = r + 1;
      final isBlank = cells.every((c) => c.trim().isEmpty);
      if (isBlank) continue;

      final name = cellAt(cells, _name);
      if (name.isEmpty) {
        issues.add(ProductImportIssue(rowNumber, 'ပစ္စည်းအမည် မရှိပါ။'));
        continue;
      }

      final sku = cellAt(cells, _sku);
      if (sku.isNotEmpty) {
        final lower = sku.toLowerCase();
        if (!seenSkus.add(lower)) {
          issues.add(
            ProductImportIssue(
              rowNumber,
              'SKU "$sku" သည် ဖိုင်ထဲတွင် ထပ်နေပါသည်။',
            ),
          );
          continue;
        }
      }

      final barcode = cellAt(cells, _barcode);
      if (barcode.isNotEmpty) {
        final lower = barcode.toLowerCase();
        if (!seenBarcodes.add(lower)) {
          issues.add(
            ProductImportIssue(
              rowNumber,
              'Barcode "$barcode" သည် ဖိုင်ထဲတွင် ထပ်နေပါသည်။',
            ),
          );
          continue;
        }
      }

      final retailRaw = cellAt(cells, _retail);
      final retail = _parseNumber(retailRaw, maxValue: _maxMoney);
      if (retailRaw.isEmpty) {
        issues.add(ProductImportIssue(rowNumber, 'လက်လီဈေး မထည့်ထားပါ။'));
        continue;
      }
      if (retail == null) {
        issues.add(
          ProductImportIssue(
            rowNumber,
            'လက်လီဈေး "$retailRaw" မမှန်ကန်ပါ။ $_rangeHint',
          ),
        );
        continue;
      }

      final wholesaleRaw = cellAt(cells, _wholesale);
      final wholesale = _parseNumber(wholesaleRaw, maxValue: _maxMoney);
      if (wholesaleRaw.isNotEmpty && wholesale == null) {
        issues.add(
          ProductImportIssue(
            rowNumber,
            'လက်ကားဈေး "$wholesaleRaw" မမှန်ကန်ပါ။ $_rangeHint',
          ),
        );
        continue;
      }

      final costRaw = cellAt(cells, _cost);
      final cost = _parseNumber(costRaw, maxValue: _maxMoney);
      if (costRaw.isNotEmpty && cost == null) {
        issues.add(
          ProductImportIssue(
            rowNumber,
            'အရင်းဈေး "$costRaw" မမှန်ကန်ပါ။ $_rangeHint',
          ),
        );
        continue;
      }

      final stockRaw = cellAt(cells, _stock);
      final stock = _parseNumber(stockRaw, maxValue: _maxStock);
      if (stockRaw.isNotEmpty && stock == null) {
        issues.add(
          ProductImportIssue(
            rowNumber,
            'လက်ကျန် "$stockRaw" မမှန်ကန်ပါ။ $_rangeHint',
          ),
        );
        continue;
      }

      final thresholdRaw = cellAt(cells, _threshold);
      final threshold = _parseNumber(thresholdRaw, maxValue: _maxThreshold);
      if (thresholdRaw.isNotEmpty && threshold == null) {
        issues.add(
          ProductImportIssue(
            rowNumber,
            'သတိပေးအဆင့် "$thresholdRaw" မမှန်ကန်ပါ။ $_rangeHint',
          ),
        );
        continue;
      }

      final unitRaw = cellAt(cells, _unit);
      final categoryRaw = cellAt(cells, _category);

      rows.add(
        ProductImportRow(
          rowNumber: rowNumber,
          name: name,
          sku: sku,
          barcode: barcode.isEmpty ? null : barcode,
          categoryName: categoryRaw.isEmpty ? null : categoryRaw,
          baseUnitName: unitRaw.isEmpty ? 'ခု' : unitRaw,
          retailPrice: retail.round(),
          wholesalePrice: wholesale?.round(),
          costPrice: (cost ?? 0).round(),
          initialStock: stock ?? 0,
          lowStockThreshold: threshold ?? 5,
        ),
      );
    }

    return ProductImportParseResult(rows: rows, issues: issues);
  }

  /// Parse a table from raw CSV / Excel bytes.
  static ProductImportParseResult parseBytes(List<int> bytes) {
    final text = CsvParser.decodeBytes(bytes);
    final table = CsvParser.parse(text);
    return parseTable(table);
  }

  static const double _maxMoney = 999999999;
  static const double _maxStock = 999999999;
  static const double _maxThreshold = 999999999;
  static const String _rangeHint = '0 မှ 999,999,999 အတွင်း ဂဏန်းသက်သက် ဖြစ်ရမည်။';

  static double? _parseNumber(String raw, {required double maxValue}) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    cleaned = cleaned
        .replaceAll(RegExp(r'\s'), '')
        .replaceAll(',', '')
        .replaceAll('ကျပ်', '')
        .replaceAll(RegExp(r'(?i)mmk'), '')
        .replaceAll(RegExp(r'[kK][sS]'), '');
    if (cleaned.isEmpty) return null;
    // The whole value must be a plain decimal number. Partial text such as
    // "1e6" or "12abc" is rejected instead of reading only the digits.
    if (!RegExp(r'^[+-]?\d+(\.\d+)?$').hasMatch(cleaned)) return null;
    final value = double.tryParse(cleaned);
    if (value == null || !value.isFinite) return null;
    if (value < 0 || value > maxValue) return null;
    return value;
  }
}
