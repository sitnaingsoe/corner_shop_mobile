part of '../shift_dialogs.dart';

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
            labelText: tr('အဖွင့် အရင်းငွေ (ကျပ်) *'),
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
          decoration: InputDecoration(
            labelText: tr('မှတ်ချက်'),
            hintText: tr('ဥပမာ - မနက်ပိုင်း အကြွေစုံ အရင်းငွေ'),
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
                  labelText: tr('ငွေပမာဏ (ကျပ်) *'),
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
                decoration: InputDecoration(
                  labelText: tr('အကြောင်းအရင်း *'),
                  hintText: tr('ဥပမာ - ရေသန့်ဖိုး၊ ကားခ'),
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
                decoration: InputDecoration(
                  labelText: tr('မှတ်ချက်'),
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
