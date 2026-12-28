part of '../shift_dialogs.dart';

class ShiftHubView extends ConsumerStatefulWidget {
  const ShiftHubView({super.key});

  @override
  ConsumerState<ShiftHubView> createState() => _ShiftHubViewState();
}

class _ShiftHubViewState extends ConsumerState<ShiftHubView> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(shiftNotifierProvider.notifier).refreshShiftState(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shiftState = ref.watch(shiftNotifierProvider);
    final report = shiftState.activeReport;
    final shift = shiftState.openShift;

    if (shift == null || report == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PosColors.border),
            boxShadow: PosShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.point_of_sale,
                      color: PosColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'ဆိုင်ဖွင့်ခြင်း (Shift Open)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const _OpenShiftForm(),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Colors.white,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PosColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.point_of_sale,
                  color: PosColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ဆိုင်းနှင့် ငွေသားအံဆွဲ',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'ဖွင့်သူ: ${shift.openedByName} • ${formatDateTime(shift.openedAt)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: PosColors.border),
                    boxShadow: PosShadows.card,
                  ),
                  child: Column(
                    children: [
                      _RowMetric(
                        label: 'အဖွင့် အရင်းငွေ (Opening Cash)',
                        value: formatMmk(shift.openingCash),
                      ),
                      _RowMetric(
                        label: '(+) ငွေသားအရောင်း (${report.saleCount} ကြိမ်)',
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
                      const Divider(height: 16),
                      _RowMetric(
                        label: 'စက်ထဲရှိသင့်ငွေ (Expected Cash)',
                        value: formatMmk(report.expectedCash),
                        isBold: true,
                        valueColor: PosColors.primary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('hub_cash_out_button'),
                        onPressed: () async {
                          await showCashMovementDialog(
                            context,
                            initialType: CashMovementType.cashOut,
                          );
                        },
                        icon: const Icon(Icons.outbox_outlined, size: 18),
                        label: const Text('အသေးသုံး (Out)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosColors.danger,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('hub_cash_in_button'),
                        onPressed: () async {
                          await showCashMovementDialog(
                            context,
                            initialType: CashMovementType.cashIn,
                          );
                        },
                        icon: const Icon(
                          Icons.move_to_inbox_outlined,
                          size: 18,
                        ),
                        label: const Text('ငွေသွင်း (In)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosColors.success,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        key: const Key('hub_x_report_button'),
                        onPressed: () =>
                            showShiftReportDialog(context, report: report),
                        icon: const Icon(Icons.summarize_outlined, size: 18),
                        label: const Text('X-Report'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('hub_close_shift_button'),
                        onPressed: () => showCloseShiftDialog(context),
                        icon: const Icon(Icons.lock_clock_outlined, size: 18),
                        label: const Text('ဆိုင်ပိတ် (Z-Report)'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                  ],
                ),
                if (report.cashMovements.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'ယနေ့ဆိုင်း အသေးသုံး / ငွေသွင်းထုတ် မှတ်တမ်း',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PosColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...report.cashMovements.map(
                    (m) => _CashMovementTile(movement: m),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
