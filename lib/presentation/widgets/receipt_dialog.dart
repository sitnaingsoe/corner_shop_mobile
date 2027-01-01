import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../providers/auth_provider.dart';
import '../providers/di_providers.dart';
import '../providers/printer_provider.dart';
import '../providers/receipt_profile_provider.dart';
import '../providers/sales_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'pin_dialogs.dart';
import 'printable_receipt_widget.dart';
import 'printer_settings_dialog.dart';
import 'sync_status_dialog.dart';

class ReceiptDialog extends ConsumerStatefulWidget {
  const ReceiptDialog({super.key, required this.receipt});

  final SaleReceipt receipt;

  @override
  ConsumerState<ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends ConsumerState<ReceiptDialog> {
  bool _showPrintPreview = false;
  bool _updatingStatus = false;
  bool _sharing = false;
  late SaleReceipt _receipt;

  @override
  void initState() {
    super.initState();
    _receipt = widget.receipt;
  }

  Future<void> _handlePrint() async {
    final printerState = ref.read(printerNotifierProvider);
    if (printerState.connectedDevice == null) {
      await showDialog<void>(
        context: context,
        builder: (_) => const PrinterSettingsDialog(),
      );
      if (ref.read(printerNotifierProvider).connectedDevice == null) return;
    }

    final err = await ref
        .read(printerNotifierProvider.notifier)
        .printReceipt(_receipt);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'ပြေစာ ပုံနှိပ်ပြီးပါပြီ'),
        backgroundColor: err != null ? PosColors.danger : PosColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleShareReceipt() async {
    setState(() => _sharing = true);
    try {
      final paperSize =
          ref.read(printerNotifierProvider).connectedDevice?.paperSize ??
          ReceiptPaperSize.mm58;
      final profile = ref.read(receiptProfileProvider);
      final payload = await ref
          .read(receiptWidgetCaptureProvider)
          .captureReceipt(
            receipt: _receipt,
            paperSize: paperSize,
            shopProfile: profile,
          );
      final dir = await getTemporaryDirectory();
      final safeName = _receipt.invoiceNumber.replaceAll(
        RegExp(r'[^A-Za-z0-9_-]'),
        '_',
      );
      final file = File('${dir.path}/receipt_$safeName.png');
      await file.writeAsBytes(payload.pngBytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text:
              '${_receipt.shopName} — ပြေစာ ${_receipt.invoiceNumber}\n'
              'ကျသင့်ငွေ ${formatMmk(_receipt.totalAmount)}',
          subject: 'ပြေစာ ${_receipt.invoiceNumber}',
        ),
      );
      if (!mounted) return;
      setState(() => _sharing = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sharing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ပြေစာပုံ မျှဝေ၍ မရပါ။ ထပ်ကြိုးစားပါ။'),
          backgroundColor: PosColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleVoidOrRefund(SaleStatus targetStatus) async {
    final payload = await showVoidOrRefundDialog(
      context,
      ref,
      targetStatus: targetStatus,
      invoiceNumber: _receipt.invoiceNumber,
      receipt: _receipt,
    );
    if (payload == null || !mounted) return;

    setState(() => _updatingStatus = true);
    try {
      final updated = await ref
          .read(salesNotifierProvider.notifier)
          .voidOrRefundSale(
            receiptId: _receipt.id,
            targetStatus: targetStatus,
            reason: payload.reason,
            approvedBy: payload.approver,
            restockItems: payload.restockItems,
            partialRefundQtys: payload.partialRefundQtys,
          );
      if (!mounted) return;
      setState(() {
        _receipt = updated;
        _updatingStatus = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            payload.restockItems
                ? '${updated.invoiceNumber} — ${targetStatus.label} (လက်ကျန်စာရင်း အလိုအလျောက် ပြန်ပေါင်းထည့်ပြီးပါပြီ)'
                : '${updated.invoiceNumber} — ${targetStatus.label} (လက်ကျန်စာရင်း ပြန်မထည့်ပါ)',
          ),
          backgroundColor: PosColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() => _updatingStatus = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: PosColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    final showSync =
        ref.watch(authNotifierProvider.select((s) => s.useLiveServer)) &&
        ref.watch(serverPosSyncEnabledProvider);
    final printerState = ref.watch(printerNotifierProvider);
    final shopProfile = ref.watch(receiptProfileProvider);
    final paperSize =
        printerState.connectedDevice?.paperSize ?? ReceiptPaperSize.mm58;

    final maxDialogHeight = MediaQuery.sizeOf(context).height - 48;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: PosColors.cardOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: maxDialogHeight > 280 ? maxDialogHeight : 280,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: CircleAvatar(
                        radius: 24,
                        backgroundColor: PosColors.primaryLightOf(context),
                        child: const Icon(
                          Icons.check_circle_outline,
                          color: PosColors.primary,
                          size: 28,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      receipt.shopName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    Text(
                      receipt.counterName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: PosColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (showSync)
                      Center(
                        child: SyncStatusBadge(status: receipt.syncStatus),
                      ),
                    if (receipt.status != SaleStatus.completed) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: PosColors.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          '${receipt.status.label}'
                          '${receipt.statusReason != null ? ' • ${receipt.statusReason}' : ''}'
                          '${receipt.approvedByName != null ? ' (${receipt.approvedByName})' : ''}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PosColors.danger,
                          ),
                        ),
                      ),
                    ],
                    if (showSync &&
                        receipt.syncStatus == SyncStatus.pending) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.warning.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'အော့ဖ်လိုင်း သိမ်းဆည်းထားသည်',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: PosColors.warning,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (receipt.hasDelivery) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('receipt_delivery_card'),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PosColors.primaryLight.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PosColors.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.local_shipping_outlined,
                                  size: 16,
                                  color: PosColors.primaryDark,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'ပို့ဆောင်မှု အခြေအနေ',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: PosColors.primaryDark,
                                    ),
                                  ),
                                ),
                                if (receipt.deliveryDate != null)
                                  Text(
                                    '${receipt.deliveryDate!.day}/${receipt.deliveryDate!.month}/${receipt.deliveryDate!.year}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                            if (receipt.deliveryAddress != null &&
                                receipt.deliveryAddress!.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                receipt.deliveryAddress!.trim(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: PosColors.textPrimary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final st in DeliveryStatus.values)
                                  ChoiceChip(
                                    key: Key('delivery_status_${st.apiValue}'),
                                    label: Text(
                                      st.label,
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    selected: receipt.deliveryStatus == st,
                                    onSelected: (_) async {
                                      final updated = await ref
                                          .read(salesNotifierProvider.notifier)
                                          .updateSaleDelivery(
                                            saleId: receipt.id,
                                            deliveryStatus: st,
                                          );
                                      if (updated != null && mounted) {
                                        setState(() => _receipt = updated);
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: PosColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: PosColors.borderOf(context)),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    receipt.invoiceNumber,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: PosColors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    formatDateTime(receipt.createdAt),
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: PosColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _MetaLine('ငွေကိုင်', receipt.cashierName),
                          if (receipt.priceTier != PriceTier.retail)
                            _MetaLine(
                              'ဈေးနှုန်းအမျိုးအစား',
                              receipt.priceTier.label,
                            ),
                          if (receipt.customerName != null &&
                              receipt.customerName!.trim().isNotEmpty)
                            _MetaLine('ဝယ်သူ', receipt.customerName!),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'ပစ္စည်းစာရင်း',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...receipt.items.map(
                      (line) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    line.productName,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${formatQty(line.qty)} ${line.unitName} × ${formatMmk(line.unitPrice)}'
                                    '${line.discountAmount > 0 ? ' (လျှော့ -${formatMmk(line.discountAmount)})' : ''}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: PosColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatMmk(line.lineTotal),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Divider(
                        height: 1,
                        color: PosColors.borderOf(context),
                      ),
                    ),
                    if (receipt.orderDiscount > 0 || receipt.taxAmount > 0)
                      _MetaLine('စုစုပေါင်း', formatMmk(receipt.subtotal)),
                    if (receipt.orderDiscount > 0)
                      _MetaLine(
                        'ဘောင်ချာလျှော့ဈေး',
                        '-${formatMmk(receipt.orderDiscount)}',
                      ),
                    if (receipt.taxAmount > 0)
                      _MetaLine('အခွန်', formatMmk(receipt.taxAmount)),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'ကျသင့်ငွေ',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          formatMmk(receipt.totalAmount),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: PosColors.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...receipt.payments.map(
                      (p) {
                        final methodLabel = p.method.label
                            .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
                            .trim();
                        return _MetaLine(
                          p.referenceNo != null
                              ? '$methodLabel (${p.referenceNo})'
                              : methodLabel,
                          formatMmk(p.amount),
                        );
                      },
                    ),
                    if (receipt.changeAmount > 0)
                      _MetaLine('ပြန်အမ်းငွေ', formatMmk(receipt.changeAmount)),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      key: const Key('toggle_receipt_preview_button'),
                      onPressed: () {
                        setState(() => _showPrintPreview = !_showPrintPreview);
                      },
                      icon: Icon(
                        _showPrintPreview
                            ? Icons.visibility_off_outlined
                            : Icons.receipt_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _showPrintPreview
                            ? 'ဘောင်ချာနမူနာ ပိတ်မည်'
                            : 'ဘောင်ချာနမူနာ ကြည့်မည်',
                      ),
                    ),
                    if (_showPrintPreview) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: PosColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: PosColors.borderOf(context),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: PrintableReceiptWidget(
                            receipt: receipt,
                            paperSize: paperSize,
                            address: shopProfile.address,
                            phone: shopProfile.phone,
                            footerText: shopProfile.footerText,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    key: const Key('print_receipt_button'),
                    onPressed: printerState.isPrinting ? null : _handlePrint,
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: Text(
                      printerState.connectedDevice != null
                          ? 'ပုံနှိပ်မည် (${printerState.connectedDevice!.name})'
                          : 'ပရင်တာချိတ်ပြီး ပုံနှိပ်မည်',
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    key: const Key('share_receipt_button'),
                    onPressed: _sharing ? null : _handleShareReceipt,
                    icon: _sharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.share_outlined, size: 18),
                    label: const Text(
                      'ပြေစာပုံ ပေးပို့မည်',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  if (receipt.status == SaleStatus.completed) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('void_receipt_button'),
                            onPressed: _updatingStatus
                                ? null
                                : () => _handleVoidOrRefund(SaleStatus.voided),
                            icon: const Icon(Icons.cancel_outlined, size: 17),
                            label: const Text('ပယ်ဖျက်မည်'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: PosColors.danger,
                              side: BorderSide(
                                color: PosColors.danger.withValues(alpha: 0.5),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('refund_receipt_button'),
                            onPressed: _updatingStatus
                                ? null
                                : () =>
                                      _handleVoidOrRefund(SaleStatus.refunded),
                            icon: const Icon(Icons.undo_outlined, size: 17),
                            label: const Text('ငွေပြန်အမ်းမည်'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: PosColors.warning,
                              side: BorderSide(
                                color: PosColors.warning.withValues(alpha: 0.6),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  FilledButton(
                    key: const Key('receipt_done_button'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'အရောင်းအသစ် စတင်မည်',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: PosColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: PosColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
