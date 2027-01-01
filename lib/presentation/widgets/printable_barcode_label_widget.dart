import '../l10n/ui.dart';

import '../../domain/entities/barcode_label_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../utils/formatters.dart';
import 'barcode_graphic_widget.dart';

/// Thermal sticker widget rendered at exact 203 DPI pixel dimensions for printing or scaled preview.
class PrintableBarcodeLabelWidget extends StatelessWidget {
  const PrintableBarcodeLabelWidget({
    super.key,
    required this.item,
    required this.config,
  });

  final BarcodeLabelItem item;
  final BarcodeLabelPrintConfig config;

  @override
  Widget build(BuildContext context) {
    final size = config.labelSize;
    final isSmall = size == LabelSize.mm30x20;
    final padding = isSmall ? 8.0 : 12.0;
    final titleFont = isSmall ? 14.0 : 18.0;
    final shopFont = isSmall ? 11.0 : 13.0;
    final priceFont = isSmall ? 15.0 : 20.0;
    final codeFont = isSmall ? 12.0 : 15.0;
    final barHeight = isSmall ? 52.0 : 88.0;
    final price = item.priceFor(config.priceMode);

    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Container(
        width: size.widthPx.toDouble(),
        height: size.heightPx.toDouble(),
        color: Colors.white,
        padding: EdgeInsets.symmetric(
          horizontal: padding,
          vertical: padding * 0.75,
        ),
        child: DefaultTextStyle(
        style: const TextStyle(color: Colors.black, height: 1.15),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (config.showShopName && config.shopName.trim().isNotEmpty)
              Text(
                config.shopName.trim(),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: shopFont,
                  fontWeight: FontWeight.w700,
                ),
              ),
            Text(
              item.productName,
              textAlign: TextAlign.center,
              maxLines: isSmall ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: titleFont,
                fontWeight: FontWeight.w800,
              ),
            ),
            Expanded(
              child: Center(
                child: BarcodeGraphicWidget(
                  code: item.barcodeValue,
                  symbology: config.symbology,
                  barHeight: barHeight,
                  fontSize: codeFont,
                ),
              ),
            ),
            if (price != null || config.showSku)
              Row(
                mainAxisAlignment: price != null && config.showSku
                    ? MainAxisAlignment.spaceBetween
                    : MainAxisAlignment.center,
                children: [
                  if (config.showSku)
                    Flexible(
                      child: Text(
                        item.sku,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: shopFont,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (price != null)
                    Text(
                      formatMmk(price),
                      style: TextStyle(
                        fontSize: priceFont,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
      ),
    );
  }
}
