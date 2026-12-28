part of '../cart_panel.dart';

class _DiscountInputDialog extends StatefulWidget {
  const _DiscountInputDialog({
    required this.title,
    required this.initialMode,
    required this.initialValue,
    required this.maxAmount,
  });

  final String title;
  final DiscountMode initialMode;
  final int initialValue;
  final int maxAmount;

  @override
  State<_DiscountInputDialog> createState() => _DiscountInputDialogState();
}

class _DiscountInputDialogState extends State<_DiscountInputDialog> {
  late DiscountMode _mode;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _controller = TextEditingController(
      text: widget.initialValue > 0 ? widget.initialValue.toString() : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _parsedRaw => int.tryParse(_controller.text.trim()) ?? 0;

  int get _clampedValue => _mode == DiscountMode.percent
      ? _parsedRaw.clamp(0, 100)
      : _parsedRaw.clamp(0, widget.maxAmount);

  int get _computedAmount => DiscountMath.computeDiscountAmount(
    baseAmount: widget.maxAmount,
    mode: _mode,
    value: _clampedValue,
  );

  void _switchMode(DiscountMode next) {
    if (_mode == next) return;
    setState(() {
      _mode = next;
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final previewNet = (widget.maxAmount - _computedAmount).clamp(
      0,
      widget.maxAmount,
    );

    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<DiscountMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: DiscountMode.amount,
                  label: Text(
                    'ကျပ် (Amount)',
                    key: Key('discount_mode_amount'),
                  ),
                ),
                ButtonSegment(
                  value: DiscountMode.percent,
                  label: Text(
                    'ရာခိုင်နှုန်း (%)',
                    key: Key('discount_mode_percent'),
                  ),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (sel) => _switchMode(sel.first),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('discount_value_field'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: _mode == DiscountMode.percent
                    ? 'လျှော့ဈေး ရာခိုင်နှုန်း (%)'
                    : 'လျှော့ဈေး ပမာဏ (ကျပ်)',
                helperText: _mode == DiscountMode.percent
                    ? '0% မှ 100% အတွင်း (မူရင်း: ${formatMmk(widget.maxAmount)})'
                    : 'အများဆုံး: ${formatMmk(widget.maxAmount)}',
              ),
            ),
            if (_mode == DiscountMode.percent) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final pct in [5, 10, 15, 20])
                    ActionChip(
                      key: Key('discount_pct_chip_$pct'),
                      label: Text('$pct%'),
                      onPressed: () {
                        _controller.text = pct.toString();
                        setState(() {});
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: PosColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PosColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'လျှော့ငွေ:',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      Text(
                        _computedAmount > 0
                            ? '-${formatMmk(_computedAmount)}'
                            : '0 ကျပ်',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PosColors.danger,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'ကျန်ငွေ:',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      Text(
                        formatMmk(previewNet),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PosColors.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        if (widget.initialValue > 0)
          TextButton(
            onPressed: () => Navigator.of(context).pop(
              const _DiscountSelection(mode: DiscountMode.amount, value: 0),
            ),
            child: const Text('ဖျက်မည်'),
          ),
        FilledButton(
          key: const Key('confirm_discount_button'),
          onPressed: () =>
              Navigator.of(context)
                  .pop(_DiscountSelection(mode: _mode, value: _clampedValue)),
          child: const Text('အတည်ပြုမည်'),
        ),
      ],
    );
  }
}

class _HoldBillLabelDialog extends StatefulWidget {
  const _HoldBillLabelDialog({
    required this.initialLabel,
    required this.defaultIndex,
  });

  final String initialLabel;
  final int defaultIndex;

  @override
  State<_HoldBillLabelDialog> createState() => _HoldBillLabelDialogState();
}

class _HoldBillLabelDialogState extends State<_HoldBillLabelDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialLabel.trim().isNotEmpty
          ? widget.initialLabel.trim()
          : 'ဆိုင်းဘောင်ချာ #${widget.defaultIndex}',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ဘောင်ချာ ခဏဆိုင်းထားရန်'),
      content: TextField(
        key: const Key('hold_bill_label_field'),
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('မှတ်ချက် / ဝယ်သူအမည်'),
          hintText: tr('ဥပမာ - ကိုမင်း / ပစ္စည်းသွားထပ်ယူ'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton.icon(
          key: const Key('confirm_hold_bill_button'),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          icon: const Icon(Icons.pause_circle_outline, size: 18),
          label: const Text('ဆိုင်းထားမည်'),
        ),
      ],
    );
  }
}

class _HeldBillsDialog extends ConsumerWidget {
  const _HeldBillsDialog({required this.onResumed});

  final void Function(String message) onResumed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cartNotifierProvider);
    final notifier = ref.read(cartNotifierProvider.notifier);
    final heldBills = state.heldBills;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 540),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.pause_presentation_outlined,
                    color: PosColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ခဏဆိုင်းထားသော ဘောင်ချာများ (${heldBills.length})',
                      style: const TextStyle(
                        fontSize: 16,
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
              if (state.cart.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.warning.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'ဘောင်ချာဟောင်းကို ပြန်ဖွင့်ပါက လက်ရှိဈေးခြင်းတောင်းကို အလိုအလျောက် ခဏဆိုင်းထားပေးပါမည်။',
                    style: TextStyle(
                      fontSize: 12,
                      color: PosColors.textPrimary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (heldBills.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    'ခဏဆိုင်းထားသော ဘောင်ချာ မရှိပါ။',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: PosColors.textSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: heldBills.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final bill = heldBills[index];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PosColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    bill.label,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  formatMmk(bill.estimatedNetBeforeTax),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: PosColors.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${bill.items.length} မျိုး (${bill.totalUnitCount} ခု) • ${formatDateTime(bill.heldAt)} • ${bill.heldByName}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: PosColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  key: Key('delete_held_bill_${bill.id}'),
                                  onPressed: () =>
                                      notifier.removeHeldBill(bill.id),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                  ),
                                  label: const Text('ဖျက်မည်'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: PosColors.danger,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.icon(
                                  key: Key('resume_held_bill_${bill.id}'),
                                  onPressed: () async {
                                    final warning = await notifier
                                        .resumeHeldBill(bill.id);
                                    if (!context.mounted) return;
                                    Navigator.of(context).pop();
                                    onResumed(
                                      warning ??
                                          '"${bill.label}" ကို ပြန်ဖွင့်ပြီးပါပြီ။',
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.play_arrow_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('ပြန်ဖွင့်မည်'),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerNameDialog extends StatefulWidget {
  const _CustomerNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_CustomerNameDialog> createState() => _CustomerNameDialogState();
}

class _CustomerNameDialogState extends State<_CustomerNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ဝယ်သူအမည် / မှတ်ချက်'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('ဝယ်သူအမည် (သို့မဟုတ် စားပွဲနံပါတ်)'),
          hintText: tr('ဥပမာ - ကိုမင်း / စားပွဲ ၂'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('သိမ်းမည်'),
        ),
      ],
    );
  }
}

class _QtyInputDialog extends StatefulWidget {
  const _QtyInputDialog({
    required this.productName,
    required this.unitName,
    required this.initialQty,
    required this.allowDecimal,
  });

  final String productName;
  final String unitName;
  final double initialQty;
  final bool allowDecimal;

  @override
  State<_QtyInputDialog> createState() => _QtyInputDialogState();
}

class _QtyInputDialogState extends State<_QtyInputDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: formatQty(widget.initialQty));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _controller.text.trim();
    final parsed = double.tryParse(raw);
    if (parsed == null || parsed <= 0) {
      setState(() => _error = '0 ထက်ကြီးသော အရေအတွက် ထည့်သွင်းပါ။');
      return;
    }
    if (!widget.allowDecimal && parsed != parsed.truncateToDouble()) {
      setState(() => _error = 'အရေအတွက်ကို ကိန်းပြည့် ထည့်သွင်းပါ။');
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('cart_qty_input_dialog'),
      title: Text(' ()'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('cart_qty_input_field'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(
              decimal: widget.allowDecimal,
            ),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: widget.allowDecimal
                  ? 'အရေအတွက် (ဥပမာ - 2.5 )'
                  : 'အရေအတွက် ()',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton(
          key: const Key('cart_qty_input_confirm'),
          onPressed: _submit,
          child: const Text('အတည်ပြုမည်'),
        ),
      ],
    );
  }
}
