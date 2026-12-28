part of '../shift_dialogs.dart';

class ShiftReportDialog extends ConsumerStatefulWidget {
  const ShiftReportDialog({super.key, required this.report});

  final ShiftReportSummary report;

  @override
  ConsumerState<ShiftReportDialog> createState() => _ShiftReportDialogState();
}

class _ShiftReportDialogState extends ConsumerState<ShiftReportDialog> {
  String? _printStatus;
  bool _printIsError = false;

  Future<void> _print() async {
    final err = await ref
        .read(printerNotifierProvider.notifier)
        .printShiftReport(widget.report);
    if (!mounted) return;
    setState(() {
      if (err != null) {
        _printStatus = err;
        _printIsError = true;
      } else {
        _printStatus = widget.report.isZReport
            ? 'Z-Report Print ထုတ်ပြီးပါပြီ'
            : 'X-Report Print ထုတ်ပြီးပါပြီ';
        _printIsError = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final s = report.shift;
    final variance = report.variance;
    final isPrinting = ref.watch(
      printerNotifierProvider.select((p) => p.isPrinting),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: report.isZReport
                          ? PosColors.primary
                          : PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      report.isZReport
                          ? 'Z-REPORT (ဆိုင်းပိတ်)'
                          : 'X-REPORT (ဆိုင်းဖွင့်ဆဲ)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: report.isZReport
                            ? Colors.white
                            : PosColors.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${s.shopName} • ${s.counterName}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'ဖွင့်: ${formatDateTime(s.openedAt)} (${s.openedByName})'
                '${s.closedAt != null ? '\nပိတ်: ${formatDateTime(s.closedAt!)} (${s.closedByName ?? '-'})' : ''}',
                style: const TextStyle(
                  fontSize: 12,
                  color: PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              const _SectionHeader('အရောင်းစာရင်း (Sales)'),
              _RowMetric(
                label: 'ပြီးစီးအရောင်း အရေအတွက်',
                value: '${report.saleCount} ကြိမ်',
              ),
              _RowMetric(
                label: 'စုစုပေါင်း ရောင်းရငွေ (Subtotal)',
                value: formatMmk(report.subtotalAmount),
              ),
              if (report.discountAmount > 0)
                _RowMetric(
                  label: 'လျှော့ဈေး စုစုပေါင်း',
                  value: '-${formatMmk(report.discountAmount)}',
                  valueColor: PosColors.warning,
                ),
              if (report.taxAmount > 0)
                _RowMetric(label: 'အခွန်', value: formatMmk(report.taxAmount)),
              _RowMetric(
                label: 'အသားတင် ရောင်းရငွေ (Net Sales)',
                value: formatMmk(report.netSalesAmount),
                isBold: true,
              ),
              if (report.voidedCount > 0)
                _RowMetric(
                  label: 'Void (${report.voidedCount})',
                  value: formatMmk(report.voidedAmount),
                  valueColor: PosColors.danger,
                ),
              if (report.refundedCount > 0)
                _RowMetric(
                  label: 'Refund (${report.refundedCount})',
                  value: formatMmk(report.refundedAmount),
                  valueColor: PosColors.danger,
                ),
              const SizedBox(height: 12),
              const _SectionHeader('ငွေပေးချေမှုနည်းလမ်းအလိုက်'),
              _RowMetric(
                label: 'ငွေသား (Cash)',
                value: formatMmk(report.cashSalesNet),
              ),
              _RowMetric(
                label: 'မိုဘိုင်းပိုက်ဆံအိတ်',
                value: formatMmk(report.mobileWalletSales),
              ),
              _RowMetric(
                label: 'ကတ် (Card)',
                value: formatMmk(report.cardSales),
              ),
              _RowMetric(
                label: 'ဘဏ်လွှဲ (Bank)',
                value: formatMmk(report.bankTransferSales),
              ),
              _RowMetric(
                label: 'အကြွေး (Credit)',
                value: formatMmk(report.creditSales),
              ),
              const SizedBox(height: 12),
              const _SectionHeader('ငွေသားအံဆွဲ ကိုက်ညှိမှု (Cash Drawer)'),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PosColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosColors.border),
                ),
                child: Column(
                  children: [
                    _RowMetric(
                      label: '(+) အဖွင့် အရင်းငွေ (Opening Cash)',
                      value: formatMmk(s.openingCash),
                    ),
                    _RowMetric(
                      label: '(+) ငွေသားအရောင်း',
                      value: formatMmk(report.cashSalesNet),
                    ),
                    _RowMetric(
                      label: '(+) ငွေသွင်း (Cash In)',
                      value: formatMmk(report.cashInTotal),
                      valueColor: PosColors.success,
                    ),
                    _RowMetric(
                      label: '(-) အသေးသုံး/ထုတ် (Cash Out)',
                      value: '-${formatMmk(report.cashOutTotal)}',
                      valueColor: PosColors.danger,
                    ),
                    if (report.priorShiftCashRefunds > 0)
                      _RowMetric(
                        label: '(-) ယခင်ဆိုင်း Refund',
                        value: '-${formatMmk(report.priorShiftCashRefunds)}',
                        valueColor: PosColors.danger,
                      ),
                    const Divider(height: 14),
                    _RowMetric(
                      label: 'စက်ထဲရှိသင့်ငွေ (Expected Cash)',
                      value: formatMmk(report.expectedCash),
                      isBold: true,
                      valueColor: PosColors.primary,
                    ),
                    if (report.actualCash != null && variance != null) ...[
                      _RowMetric(
                        label: 'အံဆွဲထဲရှိ တကယ့်ငွေသား (Actual Cash)',
                        value: formatMmk(report.actualCash!),
                        isBold: true,
                      ),
                      const SizedBox(height: 6),
                      _VarianceBanner(variance: variance),
                    ],
                  ],
                ),
              ),
              if (s.closingNote != null && s.closingNote!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'ဆိုင်ပိတ်မှတ်ချက်: ${s.closingNote}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ],
              if (report.cashMovements.isNotEmpty) ...[
                const SizedBox(height: 12),
                _SectionHeader(
                  'အသေးသုံး / ငွေသွင်းထုတ် မှတ်တမ်း (${report.cashMovements.length})',
                ),
                ...report.cashMovements.map(
                  (m) => _CashMovementTile(movement: m),
                ),
              ],
              if (_printStatus != null) ...[
                const SizedBox(height: 10),
                Text(
                  _printStatus!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _printIsError ? PosColors.danger : PosColors.success,
                  ),
                ),
              ],
              if (report.isZReport) ...[
                const SizedBox(height: 12),
                Container(
                  key: const Key('z_report_backup_reminder'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PosColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: PosColors.warning.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.backup_outlined,
                            size: 18,
                            color: PosColors.warning,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ဆိုင်ပိတ်ပြီးပါပြီ — Backup ထုတ်သိမ်းရန် မမေ့ပါနှင့်',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('z_report_backup_button'),
                        onPressed: () => showBackupRestoreDialog(context),
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Backup ထုတ်သိမ်းမည်'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosColors.warning,
                          side: BorderSide(
                            color: PosColors.warning.withValues(alpha: 0.7),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('print_shift_report_button'),
                      onPressed: isPrinting ? null : _print,
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: Text(
                        report.isZReport ? 'Print Z-Report' : 'Print X-Report',
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                  if (!report.isZReport) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('report_close_shift_button'),
                        onPressed: () async {
                          final navContext = Navigator.of(context).context;
                          Navigator.of(context).pop();
                          await showCloseShiftDialog(navContext);
                        },
                        icon: const Icon(Icons.lock_clock_outlined, size: 18),
                        label: const Text('ဆိုင်ပိတ်မည်'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: PosColors.textSecondary,
        ),
      ),
    );
  }
}

class _RowMetric extends StatelessWidget {
  const _RowMetric({
    required this.label,
    required this.value,
    this.isBold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: isBold ? 13.5 : 13,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                color: PosColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: isBold ? 14.5 : 13,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor ?? PosColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _VarianceBanner extends StatelessWidget {
  const _VarianceBanner({required this.variance});
  final int variance;

  @override
  Widget build(BuildContext context) {
    final Color color;
    final IconData icon;
    final String title;
    final String valueText;

    if (variance == 0) {
      color = PosColors.success;
      icon = Icons.check_circle_outline;
      title = 'ငွေစာရင်း ကိုက်ညီပါသည် (Balanced)';
      valueText = '0 ကျပ်';
    } else if (variance > 0) {
      color = const Color(0xFF0284C7);
      icon = Icons.trending_up;
      title = 'ပိုငွေ (Over)';
      valueText = '+${formatMmk(variance)}';
    } else {
      color = PosColors.danger;
      icon = Icons.warning_amber_rounded;
      title = 'လိုငွေ (Short)';
      valueText = formatMmk(variance);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          Text(
            valueText,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CashMovementTile extends StatelessWidget {
  const _CashMovementTile({required this.movement});
  final CashDrawerMovement movement;

  @override
  Widget build(BuildContext context) {
    final isIn = movement.type == CashMovementType.cashIn;
    final color = isIn ? PosColors.success : PosColors.danger;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        children: [
          Icon(
            isIn ? Icons.move_to_inbox_outlined : Icons.outbox_outlined,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movement.reason,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${movement.actorName} • ${formatDateTime(movement.createdAt)}'
                  '${movement.note != null ? ' • ${movement.note}' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${isIn ? '+' : '-'}${formatMmk(movement.amount)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
