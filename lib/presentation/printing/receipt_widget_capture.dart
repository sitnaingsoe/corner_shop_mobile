import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import '../l10n/ui.dart';

import '../../domain/entities/barcode_label_entities.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/entities/shift_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../widgets/printable_barcode_label_widget.dart';
import '../widgets/printable_receipt_widget.dart';

/// Renders Flutter receipt widgets offscreen into PNG + raw RGBA bitmap payloads.
class ReceiptWidgetCapture {
  const ReceiptWidgetCapture();

  Future<ReceiptImagePayload> captureReceipt({
    required SaleReceipt receipt,
    required ReceiptPaperSize paperSize,
    ReceiptShopProfile? shopProfile,
  }) {
    return captureWidget(
      widget: PrintableReceiptWidget(
        receipt: receipt,
        paperSize: paperSize,
        address: shopProfile?.address ?? '',
        phone: shopProfile?.phone ?? '',
        footerText:
            shopProfile?.effectiveFooter ??
            ReceiptShopProfile.defaultFooterText,
      ),
      paperSize: paperSize,
    );
  }

  Future<ReceiptImagePayload> captureTestPage({
    required String shopName,
    required String counterName,
    required ReceiptPaperSize paperSize,
  }) {
    return captureWidget(
      widget: PrintableTestPageWidget(
        shopName: shopName,
        counterName: counterName,
        paperSize: paperSize,
      ),
      paperSize: paperSize,
    );
  }

  Future<ReceiptImagePayload> captureShiftReport({
    required ShiftReportSummary report,
    required ReceiptPaperSize paperSize,
  }) {
    return captureWidget(
      widget: PrintableShiftReportWidget(report: report, paperSize: paperSize),
      paperSize: paperSize,
    );
  }

  Future<ReceiptImagePayload> captureBarcodeLabel({
    required BarcodeLabelItem item,
    required BarcodeLabelPrintConfig config,
  }) {
    return captureFixedSizeWidget(
      widget: PrintableBarcodeLabelWidget(item: item, config: config),
      widthPx: config.labelSize.widthPx,
      heightPx: config.labelSize.heightPx,
      paperWidthMm: config.labelSize.widthMm,
    );
  }

  Future<ReceiptImagePayload> captureFixedSizeWidget({
    required Widget widget,
    required int widthPx,
    required int heightPx,
    required int paperWidthMm,
  }) async {
    final targetWidth = widthPx.toDouble();
    final targetHeight = heightPx.toDouble();

    final repaintBoundary = RenderRepaintBoundary();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final renderView = RenderView(
      view: view,
      child: RenderPositionedBox(
        alignment: Alignment.topCenter,
        child: repaintBoundary,
      ),
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(
          Size(targetWidth, targetHeight),
        ),
        physicalConstraints: BoxConstraints.tight(
          Size(targetWidth, targetHeight),
        ),
        devicePixelRatio: 1.0,
      ),
    );

    final pipelineOwner = PipelineOwner();
    final buildOwner = BuildOwner(focusManager: FocusManager());
    pipelineOwner.rootNode = renderView;
    renderView.prepareInitialFrame();

    final rootElement = RenderObjectToWidgetAdapter<RenderBox>(
      container: repaintBoundary,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(targetWidth, targetHeight),
            devicePixelRatio: 1.0,
          ),
          child: Material(
            color: Colors.white,
            child: SizedBox(
              width: targetWidth,
              height: targetHeight,
              child: widget,
            ),
          ),
        ),
      ),
    ).attachToRenderTree(buildOwner);

    ui.Image? image;
    try {
      buildOwner.buildScope(rootElement);
      buildOwner.finalizeTree();

      pipelineOwner.flushLayout();
      pipelineOwner.flushCompositingBits();
      pipelineOwner.flushPaint();

      image = await repaintBoundary.toImage(pixelRatio: 1.0);
      final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
      final rgbaData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (pngData == null || rgbaData == null) {
        throw const PosException(
          'Barcode စတစ်ကာပုံ ပြောင်းလဲရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
        );
      }

      return ReceiptImagePayload(
        pngBytes: pngData.buffer.asUint8List(),
        rgbaBytes: rgbaData.buffer.asUint8List(),
        widthPx: image.width,
        heightPx: image.height,
        paperWidthMm: paperWidthMm,
      );
    } finally {
      image?.dispose();
      rootElement.detachRenderObject();
      buildOwner.finalizeTree();
    }
  }

  Future<ReceiptImagePayload> captureWidget({
    required Widget widget,
    required ReceiptPaperSize paperSize,
  }) async {
    final targetWidth = paperSize.widthPx.toDouble();
    const maxCanvasHeight = 10000.0;

    final repaintBoundary = RenderRepaintBoundary();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final renderView = RenderView(
      view: view,
      child: RenderPositionedBox(
        alignment: Alignment.topCenter,
        child: repaintBoundary,
      ),
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(
          Size(targetWidth, maxCanvasHeight),
        ),
        physicalConstraints: BoxConstraints.tight(
          Size(targetWidth, maxCanvasHeight),
        ),
        devicePixelRatio: 1.0,
      ),
    );

    final pipelineOwner = PipelineOwner();
    final buildOwner = BuildOwner(focusManager: FocusManager());
    pipelineOwner.rootNode = renderView;
    renderView.prepareInitialFrame();

    final rootElement = RenderObjectToWidgetAdapter<RenderBox>(
      container: repaintBoundary,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(
            size: Size(targetWidth, maxCanvasHeight),
            devicePixelRatio: 1.0,
          ),
          child: Material(
            color: Colors.white,
            child: SizedBox(width: targetWidth, child: widget),
          ),
        ),
      ),
    ).attachToRenderTree(buildOwner);

    ui.Image? image;
    try {
      buildOwner.buildScope(rootElement);
      buildOwner.finalizeTree();

      pipelineOwner.flushLayout();
      pipelineOwner.flushCompositingBits();
      pipelineOwner.flushPaint();

      image = await repaintBoundary.toImage(pixelRatio: 1.0);
      final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
      final rgbaData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (pngData == null || rgbaData == null) {
        throw const PosException(
          'ဘောင်ချာပုံ ပြောင်းလဲရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
        );
      }

      return ReceiptImagePayload(
        pngBytes: pngData.buffer.asUint8List(),
        rgbaBytes: rgbaData.buffer.asUint8List(),
        widthPx: image.width,
        heightPx: image.height,
        paperWidthMm: paperSize.widthMm,
      );
    } finally {
      image?.dispose();
      rootElement.detachRenderObject();
      buildOwner.finalizeTree();
    }
  }
}
