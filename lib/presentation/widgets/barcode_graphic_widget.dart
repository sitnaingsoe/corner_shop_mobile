import '../l10n/ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/utils/barcode_generator.dart';

/// Draws crisp 1D barcode bars (Code 128 or EAN-13) with human-readable label text.
class BarcodeGraphicWidget extends StatelessWidget {
  const BarcodeGraphicWidget({
    super.key,
    required this.code,
    required this.symbology,
    this.barHeight = 52,
    this.fontSize = 13,
    this.showHumanReadable = true,
  });

  final String code;
  final BarcodeSymbology symbology;
  final double barHeight;
  final double fontSize;
  final bool showHumanReadable;

  @override
  Widget build(BuildContext context) {
    List<bool>? modules;
    String displayCode = code.trim();
    String? fallbackError;

    try {
      if (symbology == BarcodeSymbology.ean13) {
        displayCode = BarcodeEncoder.normalizeEan13(displayCode);
      }
      modules = BarcodeEncoder.encode(code: displayCode, symbology: symbology);
    } catch (_) {
      // Fallback to Code 128 if product SKU/barcode isn't numeric EAN-13.
      try {
        modules = BarcodeEncoder.encodeCode128B(displayCode);
      } catch (_) {
        fallbackError = displayCode.isEmpty
            ? 'Barcode ထည့်သွင်းပါ'
            : 'Barcode ပုံစံ မမှန်ပါ ($displayCode)';
      }
    }

    if (modules == null) {
      return Center(
        child: Text(
          fallbackError ?? displayCode,
          style: TextStyle(fontSize: fontSize, color: Colors.black),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: barHeight,
          child: CustomPaint(painter: _BarcodeBarsPainter(modules: modules)),
        ),
        if (showHumanReadable) ...[
          const SizedBox(height: 2),
          Text(
            displayCode,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: Colors.black,
              height: 1.05,
            ),
          ),
        ],
      ],
    );
  }
}

class _BarcodeBarsPainter extends CustomPainter {
  const _BarcodeBarsPainter({required this.modules});

  final List<bool> modules;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = Colors.white;
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (modules.isEmpty || size.width <= 0 || size.height <= 0) return;

    // Quiet zone on both sides (~6 modules each) for reliable scanner reading.
    const quietModules = 6;
    final totalModules = modules.length + quietModules * 2;
    final moduleWidth = size.width / totalModules;

    final barPaint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    var runStart = -1;
    for (var i = 0; i <= modules.length; i++) {
      final isBar = i < modules.length && modules[i];
      if (isBar && runStart == -1) {
        runStart = i;
      } else if (!isBar && runStart != -1) {
        final left = (quietModules + runStart) * moduleWidth;
        final width = (i - runStart) * moduleWidth;
        canvas.drawRect(Rect.fromLTWH(left, 0, width, size.height), barPaint);
        runStart = -1;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodeBarsPainter oldDelegate) {
    return oldDelegate.modules != modules;
  }
}
