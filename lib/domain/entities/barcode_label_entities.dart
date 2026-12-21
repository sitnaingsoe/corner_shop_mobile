import 'pos_enums.dart';

enum BarcodeLabelPriceMode {
  retail('RETAIL', 'လက်လီဈေး'),
  wholesale('WHOLESALE', 'လက်ကားဈေး'),
  none('NONE', 'ဈေးမဖော်ပြပါ');

  const BarcodeLabelPriceMode(this.apiValue, this.label);

  final String apiValue;
  final String label;
}

class BarcodeLabelItem {
  const BarcodeLabelItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.barcodeValue,
    required this.unitName,
    required this.retailPrice,
    required this.wholesalePrice,
    this.copies = 1,
  });

  final String productId;
  final String productName;
  final String sku;
  final String barcodeValue;
  final String unitName;
  final int retailPrice;
  final int wholesalePrice;
  final int copies;

  int? priceFor(BarcodeLabelPriceMode mode) {
    return switch (mode) {
      BarcodeLabelPriceMode.retail => retailPrice,
      BarcodeLabelPriceMode.wholesale => wholesalePrice,
      BarcodeLabelPriceMode.none => null,
    };
  }

  BarcodeLabelItem copyWith({String? barcodeValue, int? copies}) {
    return BarcodeLabelItem(
      productId: productId,
      productName: productName,
      sku: sku,
      barcodeValue: barcodeValue ?? this.barcodeValue,
      unitName: unitName,
      retailPrice: retailPrice,
      wholesalePrice: wholesalePrice,
      copies: copies ?? this.copies,
    );
  }
}

class BarcodeLabelPrintConfig {
  const BarcodeLabelPrintConfig({
    required this.shopName,
    required this.labelSize,
    required this.symbology,
    required this.printerLanguage,
    required this.priceMode,
    this.showShopName = true,
    this.showSku = true,
  });

  final String shopName;
  final LabelSize labelSize;
  final BarcodeSymbology symbology;
  final LabelPrinterLanguage printerLanguage;
  final BarcodeLabelPriceMode priceMode;
  final bool showShopName;
  final bool showSku;
}
