import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shift_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/printer_provider.dart';
import '../providers/shift_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'backup_restore_dialog.dart';

Future<ShiftRecord?> showOpenShiftDialog(BuildContext context) {
  return showDialog<ShiftRecord>(
    context: context,
    builder: (_) => const OpenShiftDialog(),
  );
}

Future<CashDrawerMovement?> showCashMovementDialog(
  BuildContext context, {
  CashMovementType initialType = CashMovementType.cashOut,
}) {
  return showDialog<CashDrawerMovement>(
    context: context,
    builder: (_) => CashMovementDialog(initialType: initialType),
  );
}

Future<ShiftReportSummary?> showCloseShiftDialog(BuildContext context) async {
  final zReport = await showDialog<ShiftReportSummary>(
    context: context,
    builder: (_) => const CloseShiftDialog(),
  );
  if (zReport != null && context.mounted) {
    await showShiftReportDialog(context, report: zReport);
  }
  return zReport;
}

Future<void> showShiftReportDialog(
  BuildContext context, {
  required ShiftReportSummary report,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ShiftReportDialog(report: report),
  );
}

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

class OpenShiftDialog extends StatelessWidget {
  const OpenShiftDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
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
                      'ဆိုင်ဖွင့်ခြင်း (Shift Open)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              _OpenShiftForm(
                onOpened: (shift) => Navigator.of(context).pop(shift),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenShiftForm extends ConsumerStatefulWidget {
  const _OpenShiftForm({this.onOpened});

  final ValueChanged<ShiftRecord>? onOpened;

  @override
  ConsumerState<_OpenShiftForm> createState() => _OpenShiftFormState();
}

class _OpenShiftFormState extends ConsumerState<_OpenShiftForm> {
  final _cashController = TextEditingController(text: '50000');
  final _noteController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _cashController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_cashController.text.trim());
    if (amount == null || amount < 0) {
      setState(() => _error = 'မှန်ကန်သော အရင်းငွေပမာဏ ထည့်သွင်းပါ။');
      return;
    }
    setState(() => _error = null);
    final shift = await ref
        .read(shiftNotifierProvider.notifier)
        .openShift(openingCash: amount, note: _noteController.text);
    if (!mounted) return;
    if (shift != null) {
      widget.onOpened?.call(shift);
    } else {
      setState(() {
        _error =
            ref.read(shiftNotifierProvider).errorMessage ?? 'ဆိုင်ဖွင့်၍ မရပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authNotifierProvider.select((s) => s.session));
    final submitting = ref.watch(
      shiftNotifierProvider.select((s) => s.isSubmitting),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (session != null)
          Text(
            '${session.counter.name} • ဖွင့်သူ: ${session.fullName}',
            style: const TextStyle(
              fontSize: 12.5,
              color: PosColors.textSecondary,
            ),
          ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('opening_cash_field'),
          controller: _cashController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'အံဆွဲထဲရှိ အရင်းငွေ (Opening Cash - ကျပ်) *',
            prefixIcon: const Icon(Icons.savings_outlined),
            errorText: _error,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final preset in [0, 20000, 50000, 100000])
              ActionChip(
                label: Text(formatMmk(preset)),
                onPressed: () =>
                    setState(() => _cashController.text = '$preset'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('opening_note_field'),
          controller: _noteController,
          decoration: const InputDecoration(
            labelText: 'မှတ်ချက် (ထည့်လိုပါက)',
            hintText: 'ဥပမာ - မနက်ပိုင်း အကြွေစုံ အရင်းငွေ',
            prefixIcon: Icon(Icons.note_outlined),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          key: const Key('confirm_open_shift_button'),
          onPressed: submitting ? null : _submit,
          icon: const Icon(Icons.lock_open_outlined),
          style: FilledButton.styleFrom(
            backgroundColor: PosColors.primary,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          label: const Text(
            'ဆိုင်ဖွင့်မည်',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class CashMovementDialog extends ConsumerStatefulWidget {
  const CashMovementDialog({
    super.key,
    this.initialType = CashMovementType.cashOut,
  });

  final CashMovementType initialType;

  @override
  ConsumerState<CashMovementDialog> createState() => _CashMovementDialogState();
}

class _CashMovementDialogState extends ConsumerState<CashMovementDialog> {
  late CashMovementType _type;
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  final _noteController = TextEditingController();
  String? _error;

  static const _cashOutPresets = [
    'ရေသန့်ဖိုး',
    'ကားခ / ပို့ဆောင်ခ',
    'နေ့လယ်စာ / လက်ဖက်ရည်',
    'လျှပ်စစ် / ဆိုင်သုံး',
  ];

  static const _cashInPresets = ['အကြွေထည့်ငွေ', 'အရင်းငွေ ထပ်ဖြည့်'];

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_amountController.text.trim()) ?? 0;
    final reason = _reasonController.text.trim();
    if (amount <= 0) {
      setState(() => _error = 'ငွေပမာဏ 0 ထက် ကြီးရပါမည်။');
      return;
    }
    if (reason.isEmpty) {
      setState(() => _error = 'အကြောင်းအရင်း ထည့်သွင်းပါ။');
      return;
    }
    setState(() => _error = null);
    final movement = await ref
        .read(shiftNotifierProvider.notifier)
        .recordCashMovement(
          type: _type,
          amount: amount,
          reason: reason,
          note: _noteController.text,
        );
    if (!mounted) return;
    if (movement != null) {
      Navigator.of(context).pop(movement);
    } else {
      setState(() {
        _error =
            ref.read(shiftNotifierProvider).errorMessage ??
            'မှတ်တမ်းတင်၍ မရပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final submitting = ref.watch(
      shiftNotifierProvider.select((s) => s.isSubmitting),
    );
    final presets = _type == CashMovementType.cashOut
        ? _cashOutPresets
        : _cashInPresets;
    final isOut = _type == CashMovementType.cashOut;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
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
                      'Cash In / Cash Out (အသေးသုံးမှတ်တမ်း)',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      key: const Key('cash_movement_type_out'),
                      selected: isOut,
                      label: const Text('Cash Out (အသေးသုံး)'),
                      avatar: const Icon(Icons.outbox_outlined, size: 17),
                      selectedColor: PosColors.danger.withValues(alpha: 0.14),
                      onSelected: (_) => setState(() {
                        _type = CashMovementType.cashOut;
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      key: const Key('cash_movement_type_in'),
                      selected: !isOut,
                      label: const Text('Cash In (ငွေသွင်း)'),
                      avatar: const Icon(
                        Icons.move_to_inbox_outlined,
                        size: 17,
                      ),
                      selectedColor: PosColors.success.withValues(alpha: 0.14),
                      onSelected: (_) => setState(() {
                        _type = CashMovementType.cashIn;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('cash_movement_amount_field'),
                controller: _amountController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'ငွေပမာဏ (ကျပ်) *',
                  prefixIcon: Icon(
                    isOut
                        ? Icons.remove_circle_outline
                        : Icons.add_circle_outline,
                    color: isOut ? PosColors.danger : PosColors.success,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('cash_movement_reason_field'),
                controller: _reasonController,
                decoration: const InputDecoration(
                  labelText: 'အကြောင်းအရင်း *',
                  hintText: 'ဥပမာ - ရေသန့်ဖိုး၊ ကားခ',
                  prefixIcon: Icon(Icons.edit_note),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: presets
                    .map(
                      (preset) => ActionChip(
                        label: Text(preset),
                        onPressed: () {
                          _reasonController.text = preset;
                          setState(() {});
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('cash_movement_note_field'),
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'အသေးစိတ်မှတ်ချက် (ထည့်လိုပါက)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('confirm_cash_movement_button'),
                onPressed: submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: isOut ? PosColors.danger : PosColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  isOut
                      ? 'ငွေထုတ် (Cash Out) မှတ်တမ်းတင်မည်'
                      : 'ငွေသွင်း (Cash In) မှတ်တမ်းတင်မည်',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
      _actualCashController.text = '$expected';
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
                  color: PosColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: PosColors.border),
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
                      valueColor: PosColors.primary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('actual_cash_field'),
                controller: _actualCashController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'အံဆွဲထဲရှိ တကယ့်ငွေသား (Actual Counted Cash) *',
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
                decoration: const InputDecoration(
                  labelText: 'ဆိုင်ပိတ်မှတ်ချက် (ကွာဟချက်ရှိပါက ရေးမှတ်ရန်)',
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
