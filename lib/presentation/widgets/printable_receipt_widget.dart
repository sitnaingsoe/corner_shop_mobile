import 'package:material_ui/material_ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/entities/shift_entities.dart';
import '../utils/formatters.dart';

class _ReceiptLayoutSpec {
  const _ReceiptLayoutSpec({
    required this.widthPx,
    required this.horizontalPadding,
    required this.verticalPadding,
    required this.titleFontSize,
    required this.subtitleFontSize,
    required this.headingFontSize,
    required this.bodyFontSize,
    required this.smallFontSize,
    required this.totalFontSize,
    required this.isWide,
  });

  factory _ReceiptLayoutSpec.forPaper(ReceiptPaperSize paperSize) {
    if (paperSize == ReceiptPaperSize.mm80) {
      return const _ReceiptLayoutSpec(
        widthPx: 576,
        horizontalPadding: 18,
        verticalPadding: 18,
        titleFontSize: 25,
        subtitleFontSize: 16,
        headingFontSize: 17,
        bodyFontSize: 16,
        smallFontSize: 14,
        totalFontSize: 21,
        isWide: true,
      );
    }
    return const _ReceiptLayoutSpec(
      widthPx: 384,
      horizontalPadding: 10,
      verticalPadding: 14,
      titleFontSize: 20,
      subtitleFontSize: 14,
      headingFontSize: 15,
      bodyFontSize: 14,
      smallFontSize: 12.5,
      totalFontSize: 18,
      isWide: false,
    );
  }

  final double widthPx;
  final double horizontalPadding;
  final double verticalPadding;
  final double titleFontSize;
  final double subtitleFontSize;
  final double headingFontSize;
  final double bodyFontSize;
  final double smallFontSize;
  final double totalFontSize;
  final bool isWide;
}

/// Flutter widget representation of a thermal receipt rendered for 58mm or 80mm paper.
class PrintableReceiptWidget extends StatelessWidget {
  const PrintableReceiptWidget({
    super.key,
    required this.receipt,
    required this.paperSize,
    this.address = '',
    this.phone = '',
    this.footerText = ReceiptShopProfile.defaultFooterText,
  });

  final SaleReceipt receipt;
  final ReceiptPaperSize paperSize;
  final String address;
  final String phone;
  final String footerText;

  @override
  Widget build(BuildContext context) {
    final spec = _ReceiptLayoutSpec.forPaper(paperSize);
    final trimmedAddress = address.trim();
    final trimmedPhone = phone.trim();
    final effectiveFooter = footerText.trim().isEmpty
        ? ReceiptShopProfile.defaultFooterText
        : footerText.trim();

    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Container(
        width: spec.widthPx,
        color: Colors.white,
        padding: EdgeInsets.symmetric(
          horizontal: spec.horizontalPadding,
          vertical: spec.verticalPadding,
        ),
        child: DefaultTextStyle(
        style: TextStyle(
          color: Colors.black,
          fontSize: spec.bodyFontSize,
          height: 1.35,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              receipt.shopName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.titleFontSize,
                fontWeight: FontWeight.w800,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              receipt.counterName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.subtitleFontSize,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),
            if (trimmedAddress.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                trimmedAddress,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: spec.smallFontSize,
                  color: Colors.black87,
                ),
              ),
            ],
            if (trimmedPhone.isNotEmpty) ...[
              const SizedBox(height: 1),
              Text(
                'ဖုန်း $trimmedPhone',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: spec.smallFontSize,
                  color: Colors.black87,
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (receipt.status != SaleStatus.completed) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.black, width: 1.5),
                ),
                child: Column(
                  children: [
                    Text(
                      receipt.status == SaleStatus.refunded
                          ? '*** ငွေပြန်အမ်းပြီး ***'
                          : '*** ပယ်ဖျက်ပြီး ***',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: spec.headingFontSize,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (receipt.statusReason != null &&
                        receipt.statusReason!.trim().isNotEmpty)
                      Text(
                        'အကြောင်းအရင်း: ${receipt.statusReason!.trim()}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: spec.smallFontSize),
                      ),
                    if (receipt.approvedByName != null &&
                        receipt.approvedByName!.trim().isNotEmpty)
                      Text(
                        'ခွင့်ပြုသူ: ${receipt.approvedByName!.trim()}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: spec.smallFontSize),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            const _ThermalDivider(),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      receipt.invoiceNumber,
                      style: TextStyle(
                        fontSize: spec.smallFontSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      formatDateTime(receipt.createdAt),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: spec.smallFontSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _KeyValueRow(
              label: 'ငွေကိုင်',
              value: receipt.cashierName,
              fontSize: spec.smallFontSize,
            ),
            if (receipt.priceTier != PriceTier.retail)
              _KeyValueRow(
                label: 'ဈေးနှုန်း',
                value: receipt.priceTier.label,
                fontSize: spec.smallFontSize,
              ),
            if (receipt.customerName != null &&
                receipt.customerName!.trim().isNotEmpty)
              _KeyValueRow(
                label: 'ဝယ်သူ',
                value: receipt.customerName!,
                fontSize: spec.smallFontSize,
              ),
            const SizedBox(height: 6),
            const _ThermalDivider(),
            const SizedBox(height: 6),
            if (spec.isWide)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        'ပစ္စည်းအမည်',
                        style: TextStyle(
                          fontSize: spec.smallFontSize,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'အရေအတွက်',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: spec.smallFontSize,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'သင့်ငွေ',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: spec.smallFontSize,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ...receipt.items.map(
              (item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: spec.isWide
                    ? _WideItemRow(item: item, spec: spec)
                    : _CompactItemRow(item: item, spec: spec),
              ),
            ),
            const SizedBox(height: 6),
            const _ThermalDivider(),
            const SizedBox(height: 6),
            if (receipt.orderDiscount > 0 || receipt.taxAmount > 0)
              _KeyValueRow(
                label: 'စုစုပေါင်း',
                value: formatMmk(receipt.subtotal),
                fontSize: spec.bodyFontSize,
              ),
            if (receipt.orderDiscount > 0)
              _KeyValueRow(
                label: 'ဘောင်ချာလျှော့ဈေး',
                value: '-${formatMmk(receipt.orderDiscount)}',
                fontSize: spec.bodyFontSize,
              ),
            if (receipt.taxAmount > 0)
              _KeyValueRow(
                label: 'အခွန်',
                value: formatMmk(receipt.taxAmount),
                fontSize: spec.bodyFontSize,
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ကျသင့်ငွေ',
                  style: TextStyle(
                    fontSize: spec.totalFontSize,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  formatMmk(receipt.totalAmount),
                  style: TextStyle(
                    fontSize: spec.totalFontSize,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const _ThermalDivider(),
            const SizedBox(height: 6),
            ...receipt.payments.map(
              (p) => _KeyValueRow(
                label: p.referenceNo != null
                    ? '${_mmLabel(p.method.label)} (${p.referenceNo})'
                    : _mmLabel(p.method.label),
                value: formatMmk(p.amount),
                fontSize: spec.smallFontSize,
              ),
            ),
            if (receipt.payments.length > 1 ||
                receipt.changeAmount > 0 ||
                receipt.payments.isEmpty ||
                receipt.paidAmount != receipt.payments.first.amount)
              _KeyValueRow(
                label: 'ပေးငွေ',
                value: formatMmk(receipt.paidAmount),
                fontSize: spec.smallFontSize,
              ),
            if (receipt.changeAmount > 0)
              _KeyValueRow(
                label: 'ပြန်အမ်းငွေ',
                value: formatMmk(receipt.changeAmount),
                fontSize: spec.bodyFontSize,
                bold: true,
              ),
            const SizedBox(height: 10),
            const _ThermalDivider(),
            const SizedBox(height: 8),
            Text(
              effectiveFooter,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.headingFontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
      ),
    );
  }
}

/// Flutter widget representation of a thermal printer test page.
class PrintableTestPageWidget extends StatelessWidget {
  const PrintableTestPageWidget({
    super.key,
    required this.shopName,
    required this.counterName,
    required this.paperSize,
  });

  final String shopName;
  final String counterName;
  final ReceiptPaperSize paperSize;

  @override
  Widget build(BuildContext context) {
    final spec = _ReceiptLayoutSpec.forPaper(paperSize);
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Container(
        width: spec.widthPx,
        color: Colors.white,
        padding: EdgeInsets.symmetric(
          horizontal: spec.horizontalPadding,
          vertical: spec.verticalPadding,
        ),
        child: DefaultTextStyle(
        style: TextStyle(
          color: Colors.black,
          fontSize: spec.bodyFontSize,
          height: 1.4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              shopName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.titleFontSize,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              counterName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.subtitleFontSize,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const _ThermalDivider(),
            const SizedBox(height: 8),
            Text(
              'ပရင်တာ စမ်းသပ်ပုံနှိပ်ခြင်း (${paperSize.widthMm} မီလီမီတာ)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.headingFontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'မြန်မာစာ ဘောင်ချာပုံနှိပ်စမ်းသပ်မှု အောင်မြင်ပါသည်။',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: spec.bodyFontSize),
            ),
            const SizedBox(height: 6),
            Text(
              formatDateTime(DateTime.now()),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: spec.smallFontSize),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
      ),
    );
  }
}

class _WideItemRow extends StatelessWidget {
  const _WideItemRow({required this.item, required this.spec});

  final ReceiptLine item;
  final _ReceiptLayoutSpec spec;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Text(
                item.productName,
                style: TextStyle(
                  fontSize: spec.bodyFontSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '${formatQty(item.qty)} ${item.unitName}',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: spec.smallFontSize),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                formatMmk(item.lineTotal),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: spec.bodyFontSize,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        Text(
          '${formatMmk(item.unitPrice)} / ${item.unitName}'
          '${item.discountAmount > 0 ? ' (လျှော့ -${formatMmk(item.discountAmount)})' : ''}',
          style: TextStyle(
            fontSize: spec.smallFontSize - 1,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }
}

class _CompactItemRow extends StatelessWidget {
  const _CompactItemRow({required this.item, required this.spec});

  final ReceiptLine item;
  final _ReceiptLayoutSpec spec;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          item.productName,
          style: TextStyle(
            fontSize: spec.bodyFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                '${formatQty(item.qty)} ${item.unitName} × ${formatMmk(item.unitPrice)}'
                '${item.discountAmount > 0 ? ' (-${formatMmk(item.discountAmount)})' : ''}',
                style: TextStyle(
                  fontSize: spec.smallFontSize,
                  color: Colors.black87,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              formatMmk(item.lineTotal),
              style: TextStyle(
                fontSize: spec.bodyFontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({
    required this.label,
    required this.value,
    required this.fontSize,
    this.bold = false,
  });

  final String label;
  final String value;
  final double fontSize;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            flex: 3,
            child: Text(
              label,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Receipt text is Myanmar only: drops bracketed English text such as
/// "(KBZ/Wave)" from a label.
String _mmLabel(String label) =>
    label.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();

class _ThermalDivider extends StatelessWidget {
  const _ThermalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(height: 1.5, color: Colors.black87);
  }
}

/// Flutter widget representation of a thermal X-Report or Z-Report.
class PrintableShiftReportWidget extends StatelessWidget {
  const PrintableShiftReportWidget({
    super.key,
    required this.report,
    required this.paperSize,
  });

  final ShiftReportSummary report;
  final ReceiptPaperSize paperSize;

  @override
  Widget build(BuildContext context) {
    final spec = _ReceiptLayoutSpec.forPaper(paperSize);
    final s = report.shift;
    final variance = report.variance;

    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Container(
        width: spec.widthPx,
        color: Colors.white,
        padding: EdgeInsets.symmetric(
          horizontal: spec.horizontalPadding,
          vertical: spec.verticalPadding,
        ),
        child: DefaultTextStyle(
        style: TextStyle(
          color: Colors.black,
          fontSize: spec.bodyFontSize,
          height: 1.35,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.shopName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.titleFontSize,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              s.counterName,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.subtitleFontSize,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              report.isZReport
                  ? 'ဆိုင်းပိတ် စာရင်းချုပ်'
                  : 'ဆိုင်းဖွင့်ဆဲ စာရင်း',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: spec.headingFontSize,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const _ThermalDivider(),
            const SizedBox(height: 6),
            _KeyValueRow(
              label: 'ဆိုင်ဖွင့်သူ',
              value: s.openedByName,
              fontSize: spec.smallFontSize,
            ),
            _KeyValueRow(
              label: 'ဖွင့်ချိန်',
              value: formatDateTime(s.openedAt),
              fontSize: spec.smallFontSize,
            ),
            if (s.closedAt != null) ...[
              _KeyValueRow(
                label: 'ဆိုင်ပိတ်သူ',
                value: s.closedByName ?? '-',
                fontSize: spec.smallFontSize,
              ),
              _KeyValueRow(
                label: 'ပိတ်ချိန်',
                value: formatDateTime(s.closedAt!),
                fontSize: spec.smallFontSize,
              ),
            ] else
              _KeyValueRow(
                label: 'စစ်ဆေးချိန်',
                value: formatDateTime(report.generatedAt),
                fontSize: spec.smallFontSize,
              ),
            const SizedBox(height: 6),
            const _ThermalDivider(),
            const SizedBox(height: 6),
            _KeyValueRow(
              label: 'ပြီးစီးအရောင်း (${report.saleCount})',
              value: formatMmk(report.netSalesAmount),
              fontSize: spec.bodyFontSize,
              bold: true,
            ),
            if (report.discountAmount > 0)
              _KeyValueRow(
                label: 'လျှော့ဈေး စုစုပေါင်း',
                value: '-${formatMmk(report.discountAmount)}',
                fontSize: spec.smallFontSize,
              ),
            if (report.taxAmount > 0)
              _KeyValueRow(
                label: 'အခွန်',
                value: formatMmk(report.taxAmount),
                fontSize: spec.smallFontSize,
              ),
            _KeyValueRow(
              label: 'ငွေသားအရောင်း',
              value: formatMmk(report.cashSalesNet),
              fontSize: spec.smallFontSize,
            ),
            if (report.mobileWalletSales > 0)
              _KeyValueRow(
                label: 'မိုဘိုင်းပိုက်ဆံအိတ်',
                value: formatMmk(report.mobileWalletSales),
                fontSize: spec.smallFontSize,
              ),
            if (report.cardSales > 0)
              _KeyValueRow(
                label: 'ကတ်',
                value: formatMmk(report.cardSales),
                fontSize: spec.smallFontSize,
              ),
            if (report.bankTransferSales > 0)
              _KeyValueRow(
                label: 'ဘဏ်လွှဲ',
                value: formatMmk(report.bankTransferSales),
                fontSize: spec.smallFontSize,
              ),
            if (report.creditSales > 0)
              _KeyValueRow(
                label: 'အကြွေးရောင်း',
                value: formatMmk(report.creditSales),
                fontSize: spec.smallFontSize,
              ),
            if (report.voidedCount > 0 || report.refundedCount > 0) ...[
              const SizedBox(height: 4),
              if (report.voidedCount > 0)
                _KeyValueRow(
                  label: 'ပယ်ဖျက် (${report.voidedCount})',
                  value: formatMmk(report.voidedAmount),
                  fontSize: spec.smallFontSize,
                ),
              if (report.refundedCount > 0)
                _KeyValueRow(
                  label: 'ငွေပြန်အမ်း (${report.refundedCount})',
                  value: formatMmk(report.refundedAmount),
                  fontSize: spec.smallFontSize,
                ),
            ],
            const SizedBox(height: 6),
            const _ThermalDivider(),
            const SizedBox(height: 6),
            _KeyValueRow(
              label: '(+) အဖွင့် အရင်းငွေ',
              value: formatMmk(s.openingCash),
              fontSize: spec.smallFontSize,
            ),
            _KeyValueRow(
              label: '(+) ငွေသားအရောင်း',
              value: formatMmk(report.cashSalesNet),
              fontSize: spec.smallFontSize,
            ),
            _KeyValueRow(
              label: '(+) ငွေသွင်း',
              value: formatMmk(report.cashInTotal),
              fontSize: spec.smallFontSize,
            ),
            _KeyValueRow(
              label: '(-) အသေးသုံး/ထုတ်',
              value: formatMmk(report.cashOutTotal),
              fontSize: spec.smallFontSize,
            ),
            if (report.priorShiftCashRefunds > 0)
              _KeyValueRow(
                label: '(-) ယခင်ဆိုင်း ငွေပြန်အမ်း',
                value: formatMmk(report.priorShiftCashRefunds),
                fontSize: spec.smallFontSize,
              ),
            const SizedBox(height: 4),
            _KeyValueRow(
              label: 'စက်ထဲရှိသင့်ငွေ',
              value: formatMmk(report.expectedCash),
              fontSize: spec.headingFontSize,
              bold: true,
            ),
            if (report.actualCash != null && variance != null) ...[
              _KeyValueRow(
                label: 'အံဆွဲထဲရှိ တကယ့်ငွေသား',
                value: formatMmk(report.actualCash!),
                fontSize: spec.headingFontSize,
                bold: true,
              ),
              _KeyValueRow(
                label: variance == 0
                    ? 'ကိုက်ညီမှု'
                    : (variance > 0 ? 'ပိုငွေ' : 'လိုငွေ'),
                value: variance > 0
                    ? '+${formatMmk(variance)}'
                    : formatMmk(variance),
                fontSize: spec.headingFontSize,
                bold: true,
              ),
            ],
            if (report.cashMovements.isNotEmpty) ...[
              const SizedBox(height: 6),
              const _ThermalDivider(),
              const SizedBox(height: 6),
              Text(
                'အသေးသုံး / ငွေသွင်းထုတ် မှတ်တမ်း',
                style: TextStyle(
                  fontSize: spec.smallFontSize,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              ...report.cashMovements.map(
                (m) => _KeyValueRow(
                  label:
                      '${m.type == CashMovementType.cashIn ? '+' : '-'} ${m.reason}',
                  value: formatMmk(m.amount),
                  fontSize: spec.smallFontSize - 0.5,
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
      ),
    );
  }
}
