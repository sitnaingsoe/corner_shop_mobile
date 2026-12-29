import 'dart:convert';
import 'dart:typed_data';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shift_entities.dart';

/// Builds raw ESC/POS command bytes for 58mm/80mm thermal receipt printers.
class EscPosReceiptBuilder {
  const EscPosReceiptBuilder();

  static const _escInit = [0x1B, 0x40];
  static const _alignLeft = [0x1B, 0x61, 0x00];
  static const _alignCenter = [0x1B, 0x61, 0x01];
  static const _boldOn = [0x1B, 0x45, 0x01];
  static const _boldOff = [0x1B, 0x45, 0x00];
  static const _feedAndCut = [0x1B, 0x64, 0x03, 0x1D, 0x56, 0x00];

  List<int> buildReceipt(SaleReceipt receipt, {int lineWidth = 32}) {
    final bytes = <int>[];
    bytes.addAll(_escInit);

    bytes.addAll(_alignCenter);
    bytes.addAll(_boldOn);
    bytes.addAll(_line(receipt.shopName));
    bytes.addAll(_boldOff);
    bytes.addAll(_line(receipt.counterName));
    if (receipt.status != SaleStatus.completed) {
      bytes.addAll(_boldOn);
      bytes.addAll(
        _line(
          receipt.status == SaleStatus.refunded
              ? '*** REFUNDED ***'
              : '*** VOIDED ***',
        ),
      );
      bytes.addAll(_boldOff);
    }
    bytes.addAll(_line('-' * lineWidth));

    bytes.addAll(_alignLeft);
    bytes.addAll(
      _twoColumns(
        receipt.invoiceNumber,
        _formatDate(receipt.createdAt),
        lineWidth,
      ),
    );
    bytes.addAll(_line('Cashier: ${receipt.cashierName}'));
    if (receipt.customerName != null) {
      bytes.addAll(_line('Customer: ${receipt.customerName}'));
    }
    bytes.addAll(_line('-' * lineWidth));

    for (final item in receipt.items) {
      bytes.addAll(_line(item.productName));
      final left =
          '${_fmtQty(item.qty)} ${item.unitName} x ${_fmtNum(item.unitPrice)}';
      final right = '${_fmtNum(item.lineTotal)} MMK';
      bytes.addAll(_twoColumns(left, right, lineWidth));
    }

    bytes.addAll(_line('-' * lineWidth));
    bytes.addAll(
      _twoColumns('Subtotal', '${_fmtNum(receipt.subtotal)} MMK', lineWidth),
    );
    if (receipt.orderDiscount > 0) {
      bytes.addAll(
        _twoColumns(
          'Discount',
          '-${_fmtNum(receipt.orderDiscount)} MMK',
          lineWidth,
        ),
      );
    }
    if (receipt.taxAmount > 0) {
      bytes.addAll(
        _twoColumns('Tax', '${_fmtNum(receipt.taxAmount)} MMK', lineWidth),
      );
    }
    bytes.addAll(_boldOn);
    bytes.addAll(
      _twoColumns('TOTAL', '${_fmtNum(receipt.totalAmount)} MMK', lineWidth),
    );
    bytes.addAll(_boldOff);
    bytes.addAll(
      _twoColumns('Paid', '${_fmtNum(receipt.paidAmount)} MMK', lineWidth),
    );
    if (receipt.changeAmount > 0) {
      bytes.addAll(
        _twoColumns(
          'Change',
          '${_fmtNum(receipt.changeAmount)} MMK',
          lineWidth,
        ),
      );
    }

    bytes.addAll(_line('-' * lineWidth));
    bytes.addAll(_alignCenter);
    bytes.addAll(_line('Thank you!'));
    bytes.addAll(_feedAndCut);
    return bytes;
  }

  List<int> buildTestPage({
    required String shopName,
    required String counterName,
    int lineWidth = 32,
  }) {
    final bytes = <int>[];
    bytes.addAll(_escInit);
    bytes.addAll(_alignCenter);
    bytes.addAll(_boldOn);
    bytes.addAll(_line(shopName));
    bytes.addAll(_boldOff);
    bytes.addAll(_line(counterName));
    bytes.addAll(_line('-' * lineWidth));
    bytes.addAll(_line('PRINTER TEST OK'));
    bytes.addAll(_line(_formatDate(DateTime.now())));
    bytes.addAll(_feedAndCut);
    return bytes;
  }

  List<int> buildShiftReport(ShiftReportSummary report, {int lineWidth = 32}) {
    final s = report.shift;
    final bytes = <int>[];
    bytes.addAll(_escInit);

    bytes.addAll(_alignCenter);
    bytes.addAll(_boldOn);
    bytes.addAll(_line(s.shopName));
    bytes.addAll(
      _line(
        report.isZReport ? 'Z-REPORT (SHIFT CLOSE)' : 'X-REPORT (MID-SHIFT)',
      ),
    );
    bytes.addAll(_boldOff);
    bytes.addAll(_line(s.counterName));
    bytes.addAll(_line('-' * lineWidth));

    bytes.addAll(_alignLeft);
    bytes.addAll(
      _line('Opened: ${_formatDate(s.openedAt)} (${s.openedByName})'),
    );
    if (s.closedAt != null) {
      bytes.addAll(
        _line('Closed: ${_formatDate(s.closedAt!)} (${s.closedByName ?? ''})'),
      );
    } else {
      bytes.addAll(_line('Printed: ${_formatDate(report.generatedAt)}'));
    }
    bytes.addAll(_line('-' * lineWidth));

    bytes.addAll(
      _twoColumns(
        'Sales (${report.saleCount})',
        '${_fmtNum(report.netSalesAmount)} MMK',
        lineWidth,
      ),
    );
    bytes.addAll(
      _twoColumns(
        'Cash Sales',
        '${_fmtNum(report.cashSalesNet)} MMK',
        lineWidth,
      ),
    );
    bytes.addAll(
      _twoColumns(
        'Wallet/Card/Bank',
        '${_fmtNum(report.nonCashCollectedSales)} MMK',
        lineWidth,
      ),
    );
    if (report.creditSales > 0) {
      bytes.addAll(
        _twoColumns(
          'Credit Sales',
          '${_fmtNum(report.creditSales)} MMK',
          lineWidth,
        ),
      );
    }
    bytes.addAll(_line('-' * lineWidth));

    bytes.addAll(
      _twoColumns('Opening Cash', '${_fmtNum(s.openingCash)} MMK', lineWidth),
    );
    bytes.addAll(
      _twoColumns(
        '+ Cash Sales',
        '${_fmtNum(report.cashSalesNet)} MMK',
        lineWidth,
      ),
    );
    bytes.addAll(
      _twoColumns('+ Cash In', '${_fmtNum(report.cashInTotal)} MMK', lineWidth),
    );
    bytes.addAll(
      _twoColumns(
        '- Cash Out',
        '${_fmtNum(report.cashOutTotal)} MMK',
        lineWidth,
      ),
    );
    if (report.priorShiftCashRefunds > 0) {
      bytes.addAll(
        _twoColumns(
          '- Prior Refunds',
          '${_fmtNum(report.priorShiftCashRefunds)} MMK',
          lineWidth,
        ),
      );
    }
    bytes.addAll(_boldOn);
    bytes.addAll(
      _twoColumns(
        'EXPECTED CASH',
        '${_fmtNum(report.expectedCash)} MMK',
        lineWidth,
      ),
    );
    bytes.addAll(_boldOff);

    if (report.actualCash != null) {
      bytes.addAll(
        _twoColumns(
          'ACTUAL CASH',
          '${_fmtNum(report.actualCash!)} MMK',
          lineWidth,
        ),
      );
      final variance = report.variance ?? 0;
      final prefix = variance > 0 ? '+' : '';
      bytes.addAll(_boldOn);
      bytes.addAll(
        _twoColumns(
          'OVER / SHORT',
          '$prefix${_fmtNum(variance)} MMK',
          lineWidth,
        ),
      );
      bytes.addAll(_boldOff);
    }

    bytes.addAll(_line('-' * lineWidth));
    bytes.addAll(_feedAndCut);
    return bytes;
  }

  /// Converts a rendered RGBA widget bitmap into ESC/POS `GS v 0` monochrome raster strips.
  List<int> buildRasterBitmap(
    ReceiptImagePayload image, {
    int stripHeight = 256,
  }) {
    final width = image.widthPx;
    final height = image.heightPx;
    final rgba = image.rgbaBytes;
    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return [..._escInit, ..._feedAndCut];
    }

    final bytesPerRow = (width + 7) ~/ 8;
    final xL = bytesPerRow & 0xFF;
    final xH = (bytesPerRow >> 8) & 0xFF;
    final out = BytesBuilder(copy: false);
    out.add(_escInit);

    for (var startY = 0; startY < height; startY += stripHeight) {
      final rows = (startY + stripHeight <= height)
          ? stripHeight
          : height - startY;
      final yL = rows & 0xFF;
      final yH = (rows >> 8) & 0xFF;

      // GS v 0 m xL xH yL yH
      out.add([0x1D, 0x76, 0x30, 0x00, xL, xH, yL, yH]);

      final stripBytes = Uint8List(bytesPerRow * rows);
      for (var yOffset = 0; yOffset < rows; yOffset++) {
        final y = startY + yOffset;
        final rowOffset = yOffset * bytesPerRow;
        for (var x = 0; x < width; x++) {
          final pixelIndex = (y * width + x) * 4;
          final r = rgba[pixelIndex];
          final g = rgba[pixelIndex + 1];
          final b = rgba[pixelIndex + 2];
          final a = rgba[pixelIndex + 3];
          // Integer luminance threshold (< 160/255) for crisp black thermal dots.
          final isDark = a > 128 && (299 * r + 587 * g + 114 * b) < 160000;
          if (isDark) {
            stripBytes[rowOffset + (x >> 3)] |= 1 << (7 - (x & 7));
          }
        }
      }
      out.add(stripBytes);
    }

    out.add(_feedAndCut);
    return out.toBytes();
  }

  /// Converts a batch of rendered label bitmaps into ESC/POS `GS v 0` strips with gaps.
  List<int> buildLabelRasterBatch(
    List<({ReceiptImagePayload image, int copies})> labels, {
    int stripHeight = 256,
  }) {
    final out = BytesBuilder(copy: false);
    out.add(_escInit);

    for (final entry in labels) {
      final safeCopies = entry.copies.clamp(1, 500);
      final singleRaster = _encodeRasterStripsOnly(
        entry.image,
        stripHeight: stripHeight,
      );
      for (var i = 0; i < safeCopies; i++) {
        out.add(singleRaster);
        // Feed ~3mm gap between stickers (ESC J 24 dots).
        out.add([0x1B, 0x4A, 24]);
      }
    }

    out.add(_feedAndCut);
    return out.toBytes();
  }

  List<int> _encodeRasterStripsOnly(
    ReceiptImagePayload image, {
    int stripHeight = 256,
  }) {
    final width = image.widthPx;
    final height = image.heightPx;
    final rgba = image.rgbaBytes;
    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return const [];
    }

    final bytesPerRow = (width + 7) ~/ 8;
    final xL = bytesPerRow & 0xFF;
    final xH = (bytesPerRow >> 8) & 0xFF;
    final out = BytesBuilder(copy: false);

    for (var startY = 0; startY < height; startY += stripHeight) {
      final rows = (startY + stripHeight <= height)
          ? stripHeight
          : height - startY;
      final yL = rows & 0xFF;
      final yH = (rows >> 8) & 0xFF;

      out.add([0x1D, 0x76, 0x30, 0x00, xL, xH, yL, yH]);

      final stripBytes = Uint8List(bytesPerRow * rows);
      for (var yOffset = 0; yOffset < rows; yOffset++) {
        final y = startY + yOffset;
        final rowOffset = yOffset * bytesPerRow;
        for (var x = 0; x < width; x++) {
          final pixelIndex = (y * width + x) * 4;
          final r = rgba[pixelIndex];
          final g = rgba[pixelIndex + 1];
          final b = rgba[pixelIndex + 2];
          final a = rgba[pixelIndex + 3];
          final isDark = a > 128 && (299 * r + 587 * g + 114 * b) < 160000;
          if (isDark) {
            stripBytes[rowOffset + (x >> 3)] |= 1 << (7 - (x & 7));
          }
        }
      }
      out.add(stripBytes);
    }
    return out.toBytes();
  }

  List<int> _line(String text) => [...utf8.encode(text), 0x0A];

  List<int> _twoColumns(String left, String right, int width) {
    final gap = (width - left.length - right.length).clamp(1, width);
    return _line('$left${' ' * gap}$right');
  }

  static String _fmtNum(int value) => value.toString();

  static String _fmtQty(double q) =>
      q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

  static String _formatDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}
