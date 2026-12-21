import 'dart:convert';
import 'dart:typed_data';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';

/// Builds TSPL thermal label printer commands (Xprinter XP-365B/420B, TSC, Gprinter).
class TsplLabelBuilder {
  const TsplLabelBuilder();

  List<int> buildBatchCommands(
    List<({ReceiptImagePayload image, int copies})> labels, {
    required LabelSize labelSize,
  }) {
    final out = BytesBuilder(copy: false);
    for (final entry in labels) {
      final safeCopies = entry.copies.clamp(1, 500);
      out.add(
        buildSingleLabel(entry.image, labelSize: labelSize, copies: safeCopies),
      );
    }
    return out.toBytes();
  }

  /// Converts a rendered RGBA label bitmap into a TSPL `BITMAP` command block.
  List<int> buildSingleLabel(
    ReceiptImagePayload image, {
    required LabelSize labelSize,
    int copies = 1,
  }) {
    final width = image.widthPx;
    final height = image.heightPx;
    final rgba = image.rgbaBytes;

    final out = BytesBuilder(copy: false);
    final gapMm = labelSize == LabelSize.mm58Roll ? 0 : 2;
    out.add(
      utf8.encode('SIZE ${labelSize.widthMm} mm, ${labelSize.heightMm} mm\r\n'),
    );
    out.add(utf8.encode('GAP $gapMm mm, 0 mm\r\n'));
    out.add(utf8.encode('DIRECTION 1\r\n'));
    out.add(utf8.encode('CLS\r\n'));

    if (width > 0 && height > 0 && rgba.length >= width * height * 4) {
      final bytesPerRow = (width + 7) ~/ 8;
      // In TSPL BITMAP, bit=0 draws a black dot and bit=1 leaves white background.
      final bitmapBytes = Uint8List(bytesPerRow * height)
        ..fillRange(0, bytesPerRow * height, 0xFF);
      for (var y = 0; y < height; y++) {
        final rowOffset = y * bytesPerRow;
        for (var x = 0; x < width; x++) {
          final pixelIndex = (y * width + x) * 4;
          final r = rgba[pixelIndex];
          final g = rgba[pixelIndex + 1];
          final b = rgba[pixelIndex + 2];
          final a = rgba[pixelIndex + 3];
          final isDark = a > 128 && (299 * r + 587 * g + 114 * b) < 160000;
          if (isDark) {
            bitmapBytes[rowOffset + (x >> 3)] &= ~(1 << (7 - (x & 7)));
          }
        }
      }
      out.add(utf8.encode('BITMAP 0,0,$bytesPerRow,$height,0,'));
      out.add(bitmapBytes);
      out.add(utf8.encode('\r\n'));
    }

    out.add(utf8.encode('PRINT ${copies.clamp(1, 500)},1\r\n'));
    return out.toBytes();
  }
}
