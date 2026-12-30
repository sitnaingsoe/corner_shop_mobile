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

    final english = ref.watch(appLanguageProvider) == AppLanguage.en;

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
                    Text(
                      english ? 'Shift & Cash Drawer' : 'ဆိုင်းနှင့် ငွေသားအံဆွဲ',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      english
                          ? '${shift.openedByName} • ${formatDateTime(shift.openedAt)}'
                          : 'ဖွင့်သူ: ${shift.openedByName} • ${formatDateTime(shift.openedAt)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: PosColors.primaryLight,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  english ? 'Open' : 'ဖွင့်ထားသည်',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.primaryDark,
                  ),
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
                // Expected Cash Hero Box
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        PosColors.primary,
                        PosColors.primaryDark,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: PosShadows.primaryGlow,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.account_balance_wallet_outlined,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              english
                                  ? 'Expected Cash in Drawer'
                                  : 'စက်ထဲရှိသင့်ငွေ',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatMmk(report.expectedCash),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Summary Boxes Grid (Opening, Cash Sales, Cash In, Cash Out)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final boxWidth = (constraints.maxWidth - 10) / 2;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: boxWidth,
                          child: _ShiftSummaryBox(
                            icon: Icons.savings_outlined,
                            label: english ? 'Opening Cash' : 'အဖွင့်အရင်းငွေ',
                            value: formatMmk(shift.openingCash),
                            accentColor: PosColors.textPrimary,
                          ),
                        ),
                        SizedBox(
                          width: boxWidth,
                          child: _ShiftSummaryBox(
                            icon: Icons.point_of_sale_outlined,
                            label: english
                                ? 'Cash Sales (${report.saleCount})'
                                : 'ငွေသားအရောင်း (${report.saleCount})',
                            value: formatMmk(report.cashSalesNet),
                            accentColor: PosColors.primary,
                          ),
                        ),
                        SizedBox(
                          width: boxWidth,
                          child: _ShiftSummaryBox(
                            icon: Icons.move_to_inbox_outlined,
                            label: english ? 'Cash In' : 'ငွေသွင်း',
                            value: '+${formatMmk(report.cashInTotal)}',
                            accentColor: PosColors.success,
                          ),
                        ),
                        SizedBox(
                          width: boxWidth,
                          child: _ShiftSummaryBox(
                            key: const Key('hub_cash_out_box'),
                            icon: Icons.outbox_outlined,
                            label: english ? 'Cash Out' : 'အသေးသုံး/ထုတ်',
                            value: '-${formatMmk(report.cashOutTotal)}',
                            accentColor: PosColors.danger,
                            onTap: () => showCashMovementDialog(
                              context,
                              initialType: CashMovementType.cashOut,
                            ),
                          ),
                        ),
                        if (report.priorShiftCashRefunds > 0)
                          SizedBox(
                            width: constraints.maxWidth,
                            child: _ShiftSummaryBox(
                              icon: Icons.undo_rounded,
                              label: english
                                  ? 'Prior Shift Refunds'
                                  : 'ယခင်ဆိုင်း Refund',
                              value: '-${formatMmk(report.priorShiftCashRefunds)}',
                              accentColor: PosColors.danger,
                            ),
                          ),
                      ],
                    );
                  },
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
                        label: Text(english ? 'Cash Out' : 'အသေးသုံး (Out)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosColors.danger,
                          side: BorderSide(
                            color: PosColors.danger.withValues(alpha: 0.45),
                          ),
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
                        label: Text(english ? 'Cash In' : 'ငွေသွင်း (In)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosColors.success,
                          side: BorderSide(
                            color: PosColors.success.withValues(alpha: 0.45),
                          ),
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
                        label: Text(
                          english ? 'Close Shift' : 'ဆိုင်ပိတ် (Z-Report)',
                        ),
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
                  Text(
                    english
                        ? 'Cash In / Out Log (${report.cashMovements.length})'
                        : 'ယနေ့ဆိုင်း အသေးသုံး / ငွေသွင်းထုတ် မှတ်တမ်း (${report.cashMovements.length})',
                    style: const TextStyle(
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

class _ShiftSummaryBox extends StatelessWidget {
  const _ShiftSummaryBox({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.accentColor,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accentColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isNeutral = accentColor == PosColors.textPrimary;
    final box = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isNeutral
              ? PosColors.border
              : accentColor.withValues(alpha: 0.25),
        ),
        boxShadow: PosShadows.subtle,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: isNeutral
                      ? PosColors.surfaceMuted
                      : accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: accentColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: accentColor,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: box,
      ),
    );
  }
}
