import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/errors/pos_failure.dart';
import '../l10n/ui.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'sales_report_export_data.dart';

/// Renders a crisp A4 PDF for [SalesReportExportData].
///
/// Uses Flutter's offscreen [RenderRepaintBoundary] so Burmese Unicode script
/// shaping (HarfBuzz) renders accurately without broken ligatures, then embeds
/// the resulting page image(s) into a standard A4 PDF document.
class SalesReportPdfBuilder {
  const SalesReportPdfBuilder();

  static const double _logicalPageWidth = 794.0;
  static const double _logicalPageHeight = 1123.0;
  static const double _capturePixelRatio = 2.0;

  Future<Uint8List> build(SalesReportExportData data) async {
    final pngBytes = await _captureReportPng(data);
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) {
      throw const PosException('PDF ပုံဖန်တီးရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။');
    }

    final pageWidthPx = decoded.width;
    final maxPageHeightPx =
        (_logicalPageHeight * _capturePixelRatio).round();

    final pageImages = <Uint8List>[];
    if (decoded.height <= maxPageHeightPx) {
      pageImages.add(pngBytes);
    } else {
      for (var y = 0; y < decoded.height; y += maxPageHeightPx) {
        final sliceHeight = (y + maxPageHeightPx > decoded.height)
            ? decoded.height - y
            : maxPageHeightPx;
        final slice = img.copyCrop(
          decoded,
          x: 0,
          y: y,
          width: pageWidthPx,
          height: sliceHeight,
        );
        pageImages.add(Uint8List.fromList(img.encodePng(slice)));
      }
    }

    final doc = pw.Document(
      title: data.isEnglish
          ? 'Sales & EOD Report (${data.dateRangeLabel})'
          : 'အရောင်းအစီရင်ခံစာ (${data.dateRangeLabel})',
      author: data.shopName,
      creator: 'Corner Shop POS',
    );

    for (final pagePng in pageImages) {
      final memoryImage = pw.MemoryImage(pagePng);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(14),
          build: (_) => pw.Align(
            alignment: pw.Alignment.topCenter,
            child: pw.Image(memoryImage, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }

    return doc.save();
  }

  Future<Uint8List> _captureReportPng(SalesReportExportData data) async {
    const targetWidth = _logicalPageWidth;
    const maxCanvasHeight = 12000.0;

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
          const Size(targetWidth, maxCanvasHeight),
        ),
        physicalConstraints: BoxConstraints.tight(
          const Size(
            targetWidth * _capturePixelRatio,
            maxCanvasHeight * _capturePixelRatio,
          ),
        ),
        devicePixelRatio: _capturePixelRatio,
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
          data: const MediaQueryData(
            size: Size(targetWidth, maxCanvasHeight),
            devicePixelRatio: _capturePixelRatio,
          ),
          child: Material(
            color: Colors.white,
            child: SizedBox(
              width: targetWidth,
              child: PrintableSalesReportWidget(data: data),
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

      image = await repaintBoundary.toImage(pixelRatio: _capturePixelRatio);
      final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (pngData == null) {
        throw const PosException('PDF ပုံဖန်တီးရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။');
      }
      return pngData.buffer.asUint8List();
    } finally {
      image?.dispose();
      rootElement.detachRenderObject();
      buildOwner.finalizeTree();
    }
  }
}

/// Clean A4-proportioned printable widget for Sales & EOD reports.
class PrintableSalesReportWidget extends StatelessWidget {
  const PrintableSalesReportWidget({super.key, required this.data});

  final SalesReportExportData data;

  @override
  Widget build(BuildContext context) {
    final en = data.isEnglish;
    final s = data.summary;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Banner
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: PosColors.primaryDark,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.shopName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        en
                            ? 'Sales & End-of-Day Report'
                            : 'အရောင်းနှင့် End-of-Day အစီရင်ခံစာ',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFCCFBF1),
                        ),
                      ),
                      if (data.counterName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          en
                              ? 'Counter: ${data.counterName}'
                              : 'ကောင်တာ: ${data.counterName}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFE2E8F0),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        data.dateRangeLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${en ? 'Generated' : 'ထုတ်ယူချိန်'}: ${formatDateTime(data.generatedAt)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFFE2E8F0),
                      ),
                    ),
                    if (data.generatedBy != null &&
                        data.generatedBy!.trim().isNotEmpty)
                      Text(
                        '${en ? 'By' : 'ထုတ်ယူသူ'}: ${data.generatedBy!.trim()}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFFE2E8F0),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // KPI Summary Row
          Row(
            children: [
              Expanded(
                child: _PdfKpiBox(
                  label: en ? 'Total Sales' : 'စုစုပေါင်း ရောင်းရငွေ',
                  value: formatMmk(s.totalAmount),
                  accent: PosColors.primaryDark,
                  highlight: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PdfKpiBox(
                  label: en ? 'Sale Count' : 'အရောင်းအကြိမ်',
                  value: en ? '${s.saleCount} bills' : '${s.saleCount} ကြိမ်',
                  accent: PosColors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PdfKpiBox(
                  label: en ? 'Paid Received' : 'လက်ခံရရှိငွေ',
                  value: formatMmk(s.paidAmount),
                  accent: PosColors.success,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PdfKpiBox(
                  label: en ? 'Credit' : 'အကြွေးကျန်',
                  value: formatMmk(s.creditAmount),
                  accent: PosColors.danger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Two-column section: Payment Breakdown + Adjustments/Tax
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 11,
                child: _PdfSectionCard(
                  title: en ? 'Payment Breakdown' : 'ငွေပေးချေမှု ခွဲခြားချက်',
                  children: [
                    _PdfRow(
                      label: en ? 'Cash' : 'ငွေသား',
                      value: formatMmk(s.cashAmount),
                    ),
                    _PdfRow(
                      label: en ? 'Mobile Wallet' : 'မိုဘိုင်းပိုက်ဆံအိတ်',
                      value: formatMmk(s.mobileWalletAmount),
                    ),
                    _PdfRow(
                      label: en ? 'Card' : 'ကတ်',
                      value: formatMmk(s.cardAmount),
                    ),
                    _PdfRow(
                      label: en ? 'Bank Transfer' : 'ဘဏ်လွှဲ',
                      value: formatMmk(s.bankTransferAmount),
                    ),
                    _PdfRow(
                      label: en ? 'Credit' : 'အကြွေး',
                      value: formatMmk(s.creditAmount),
                      valueColor: PosColors.danger,
                    ),
                    const Divider(height: 14, color: PosColors.border),
                    _PdfRow(
                      label: en ? 'Total' : 'စုစုပေါင်း',
                      value: formatMmk(
                        s.cashAmount +
                            s.mobileWalletAmount +
                            s.cardAmount +
                            s.bankTransferAmount +
                            s.creditAmount,
                      ),
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 10,
                child: _PdfSectionCard(
                  title: en
                      ? 'Sales Details & Deductions'
                      : 'အရောင်းအသေးစိတ်နှင့် ထုတ်ငွေ',
                  children: [
                    _PdfRow(
                      label: en ? 'Subtotal' : 'မူလစုစုပေါင်း',
                      value: formatMmk(s.subtotalAmount),
                    ),
                    _PdfRow(
                      label: en ? 'Discount' : 'လျှော့ဈေး',
                      value: formatMmk(s.discountAmount),
                      valueColor: PosColors.warning,
                    ),
                    _PdfRow(
                      label: en ? 'Tax' : 'အခွန်',
                      value: formatMmk(s.taxAmount),
                    ),
                    _PdfRow(
                      label: en
                          ? 'Voided (${s.voidedCount})'
                          : 'ပယ်ဖျက် (${s.voidedCount} ခု)',
                      value: formatMmk(s.voidedAmount),
                    ),
                    _PdfRow(
                      label: en
                          ? 'Refunded (${s.refundedCount})'
                          : 'ပြန်အမ်း (${s.refundedCount} ခု)',
                      value: formatMmk(s.refundedAmount),
                    ),
                    _PdfRow(
                      label: en ? 'Cash-Out Expenses' : 'အသေးသုံး ထုတ်ငွေ',
                      value: formatMmk(s.cashOutExpenses),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Profit Summary (Only when permitted)
          if (data.includeProfit) ...[
            const SizedBox(height: 14),
            _PdfSectionCard(
              title: en
                  ? 'Profit & Cost Summary'
                  : 'အရင်းဈေးနှင့် အမြတ် အကျဉ်းချုပ်',
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _PdfMiniStat(
                        label: en
                            ? 'Net Revenue (Excl. Tax)'
                            : 'အခွန်ဖယ်ပြီး ရောင်းရငွေ',
                        value: formatMmk(s.netRevenueExclTax),
                      ),
                    ),
                    Expanded(
                      child: _PdfMiniStat(
                        label: en ? 'Total Cost (COGS)' : 'စုစုပေါင်း အရင်းဈေး',
                        value: formatMmk(s.totalCostAmount),
                      ),
                    ),
                    Expanded(
                      child: _PdfMiniStat(
                        label: en ? 'Gross Profit' : 'အသားတင် အမြတ်',
                        value: formatMmk(s.grossProfitAmount),
                        valueColor: s.grossProfitAmount >= 0
                            ? PosColors.success
                            : PosColors.danger,
                        bold: true,
                      ),
                    ),
                    Expanded(
                      child: _PdfMiniStat(
                        label: en ? 'Profit Margin' : 'အမြတ် ရာခိုင်နှုန်း',
                        value: '${s.profitMarginPercent.toStringAsFixed(1)}%',
                        valueColor: PosColors.primaryDark,
                        bold: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],

          // Top Selling Products (Only for non-cashier)
          if (data.includeTopSelling) ...[
            const SizedBox(height: 14),
            _PdfSectionCard(
              title: en
                  ? 'Top Selling Products (${s.topSellingProducts.length})'
                  : 'အရောင်းရဆုံး ပစ္စည်းများ (${s.topSellingProducts.length})',
              children: [
                if (s.topSellingProducts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      en
                          ? 'No product sales recorded in this period.'
                          : 'ဤရက်အတွင်း ပစ္စည်းအရောင်းမှတ်တမ်း မရှိပါ။',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.textMuted,
                      ),
                    ),
                  )
                else
                  _PdfTopSellingTable(
                    products: s.topSellingProducts,
                    includeProfit: data.includeProfit,
                    isEnglish: en,
                  ),
              ],
            ),
          ],

          const SizedBox(height: 18),
          const Divider(height: 1, color: PosColors.border),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Corner Shop POS • ${data.shopName}',
                style: const TextStyle(
                  fontSize: 10,
                  color: PosColors.textMuted,
                ),
              ),
              Text(
                data.dateRangeLabel,
                style: const TextStyle(
                  fontSize: 10,
                  color: PosColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PdfKpiBox extends StatelessWidget {
  const _PdfKpiBox({
    required this.label,
    required this.value,
    required this.accent,
    this.highlight = false,
  });

  final String label;
  final String value;
  final Color accent;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: highlight ? PosColors.primarySoft : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? PosColors.primaryLight : PosColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: PosColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _PdfSectionCard extends StatelessWidget {
  const _PdfSectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: PosColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _PdfRow extends StatelessWidget {
  const _PdfRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: bold ? PosColors.textPrimary : PosColors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor ?? PosColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PdfMiniStat extends StatelessWidget {
  const _PdfMiniStat({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              color: PosColors.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: valueColor ?? PosColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PdfTopSellingTable extends StatelessWidget {
  const _PdfTopSellingTable({
    required this.products,
    required this.includeProfit,
    required this.isEnglish,
  });

  final List<dynamic> products;
  final bool includeProfit;
  final bool isEnglish;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              const SizedBox(
                width: 26,
                child: Text(
                  '#',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  isEnglish ? 'Product' : 'ပစ္စည်းအမည်',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  isEnglish ? 'Qty' : 'အရေအတွက်',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  isEnglish ? 'Revenue' : 'ရောင်းရငွေ',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              if (includeProfit)
                Expanded(
                  flex: 2,
                  child: Text(
                    isEnglish ? 'Profit' : 'အမြတ်',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        for (var i = 0; i < products.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6.5),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: PosColors.textMuted,
                    ),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Text(
                    '${products[i].productName}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: PosColors.textPrimary,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    '${formatQty(products[i].qtySold)} ${products[i].unitName}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 11,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    formatMmk(products[i].revenueAmount),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: PosColors.textPrimary,
                    ),
                  ),
                ),
                if (includeProfit)
                  Expanded(
                    flex: 2,
                    child: Text(
                      formatMmk(products[i].profitAmount),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: products[i].profitAmount >= 0
                            ? PosColors.success
                            : PosColors.danger,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
