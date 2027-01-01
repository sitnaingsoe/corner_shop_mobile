part of '../shift_dialogs.dart';

class CloseShiftDialog extends ConsumerStatefulWidget {
  const CloseShiftDialog({super.key});

  @override
  ConsumerState<CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends ConsumerState<CloseShiftDialog> {
  final _actualCashController = TextEditingController();
  final _noteController = TextEditingController();
  bool _showDenomCounter = false;
  final Map<int, int> _denomCounts = {
    10000: 0,
    5000: 0,
    1000: 0,
    500: 0,
    200: 0,
    100: 0,
    50: 0,
  };
  String? _error;

  @override
  void initState() {
    super.initState();
    final expected = ref.read(shiftNotifierProvider).activeReport?.expectedCash;
    if (expected != null) {
      _actualCashController.text = '${expected < 0 ? 0 : expected}';
    }
  }

  @override
  void dispose() {
    _actualCashController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _countedDenomTotal =>
      _denomCounts.entries.fold<int>(0, (sum, e) => sum + e.key * e.value);

  void _updateDenom(int denom, int delta) {
    setState(() {
      final next = (_denomCounts[denom] ?? 0) + delta;
      _denomCounts[denom] = next < 0 ? 0 : next;
      _actualCashController.text = '$_countedDenomTotal';
    });
  }

  Future<void> _submit() async {
    final actualCash = int.tryParse(_actualCashController.text.trim());
    if (actualCash == null || actualCash < 0) {
      setState(() => _error = 'အံဆွဲထဲရှိ တကယ့်ငွေသားပမာဏ ထည့်သွင်းပါ။');
      return;
    }
    setState(() => _error = null);
    final report = await ref
        .read(shiftNotifierProvider.notifier)
        .closeShift(actualCash: actualCash, note: _noteController.text);
    if (!mounted) return;
    if (report != null) {
      Navigator.of(context).pop(report);
    } else {
      setState(() {
        _error =
            ref.read(shiftNotifierProvider).errorMessage ??
            'ဆိုင်ပိတ် စာရင်းချုပ်၍ မရပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final shiftState = ref.watch(shiftNotifierProvider);
    final report = shiftState.activeReport;
    final shift = shiftState.openShift;
    if (shift == null || report == null) {
      return const SizedBox.shrink();
    }

    final expected = report.expectedCash;
    final actual = int.tryParse(_actualCashController.text.trim());
    final variance = actual != null ? actual - expected : null;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: PosColors.cardOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'ဆိုင်ပိတ် စာရင်းချုပ် (Z-Report)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: shiftState.isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PosColors.surfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: PosColors.borderOf(context)),
                ),
                child: Column(
                  children: [
                    _RowMetric(
                      label: 'အဖွင့် အရင်းငွေ',
                      value: formatMmk(shift.openingCash),
                    ),
                    _RowMetric(
                      label: '(+) ငွေသားအရောင်း',
                      value: formatMmk(report.cashSalesNet),
                    ),
                    _RowMetric(
                      label: '(+) ငွေသွင်း (Cash In)',
                      value: formatMmk(report.cashInTotal),
                    ),
                    _RowMetric(
                      label: '(-) အသေးသုံး/ထုတ် (Cash Out)',
                      value: '-${formatMmk(report.cashOutTotal)}',
                    ),
                    if (report.priorShiftCashRefunds > 0)
                      _RowMetric(
                        label: '(-) ယခင်ဆိုင်း Refund',
                        value: '-${formatMmk(report.priorShiftCashRefunds)}',
                      ),
                    const Divider(height: 14),
                    _RowMetric(
                      label: 'စက်ထဲရှိသင့်သော ငွေသား (Expected)',
                      value: formatMmk(expected),
                      isBold: true,
                      valueColor: expected < 0
                          ? PosColors.danger
                          : PosColors.primary,
                    ),
                  ],
                ),
              ),
              if (expected < 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PosColors.danger.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: PosColors.danger,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Expected Cash သည် အနှုတ်ဖြစ်နေပါသည်။ Opening Cash မထည့်မိခြင်း (သို့) အပြင်ငွေဖြင့် Supplier/အသုံးစရိတ် ပေးချေထားခြင်း ဖြစ်နိုင်ပါသည်။ လိုအပ်ပါက Cash In အရင်ထည့်၍ ပြန်ညှိနိုင်ပါသည်။',
                          style: TextStyle(
                            fontSize: 12,
                            color: PosColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                key: const Key('actual_cash_field'),
                controller: _actualCashController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: tr('အံဆွဲထဲရှိ ငွေသား (ကျပ်) *'),
                  prefixIcon: const Icon(Icons.payments_outlined),
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _showDenomCounter = !_showDenomCounter),
                  icon: Icon(
                    _showDenomCounter
                        ? Icons.expand_less
                        : Icons.calculate_outlined,
                    size: 18,
                  ),
                  label: Text(
                    _showDenomCounter
                        ? 'ငွေစက္ကူရေတွက်ဇယား ပိတ်ရန်'
                        : 'ငွေစက္ကူအမျိုးအစားအလိုက် ရေတွက်ရန်',
                  ),
                ),
              ),
              if (_showDenomCounter) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Column(
                    children: _denomCounts.entries.map((entry) {
                      final denom = entry.key;
                      final count = entry.value;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${formatMmk(denom)} × $count = ${formatMmk(denom * count)}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                size: 18,
                              ),
                              onPressed: () => _updateDenom(denom, -1),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.add_circle_outline,
                                size: 18,
                              ),
                              onPressed: () => _updateDenom(denom, 1),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (variance != null) ...[
                const SizedBox(height: 6),
                _VarianceBanner(variance: variance),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('closing_note_field'),
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: tr('ဆိုင်ပိတ်မှတ်ချက် (ကွာဟချက်ရှိပါက ရေးမှတ်ရန်)'),
                  prefixIcon: Icon(Icons.note_outlined),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('confirm_close_shift_button'),
                onPressed: shiftState.isSubmitting ? null : _submit,
                icon: const Icon(Icons.fact_check_outlined),
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                label: const Text(
                  'ဆိုင်ပိတ်ပြီး Z-Report ထုတ်မည်',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
