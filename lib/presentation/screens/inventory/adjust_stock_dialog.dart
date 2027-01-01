part of '../inventory_screen.dart';

class _AdjustPayload {
  const _AdjustPayload({
    required this.type,
    required this.signedQty,
    this.note,
    this.expiryDate,
    this.newThreshold,
    this.newCostPrice,
  });

  final StockAdjustmentType type;
  final double signedQty;
  final String? note;
  final DateTime? expiryDate;
  final double? newThreshold;
  final int? newCostPrice;
}

class _AdjustStockDialog extends ConsumerStatefulWidget {
  const _AdjustStockDialog({required this.item, this.canEditCost = false});

  final InventoryItem item;
  final bool canEditCost;

  @override
  ConsumerState<_AdjustStockDialog> createState() => _AdjustStockDialogState();
}

class _AdjustStockDialogState extends ConsumerState<_AdjustStockDialog> {
  StockAdjustmentType _type = StockAdjustmentType.purchaseReceive;
  final _qtyController = TextEditingController(text: '10');
  final _noteController = TextEditingController();
  late final TextEditingController _thresholdController;
  late final TextEditingController _costController;
  DateTime? _expiryDate;
  String? _error;

  static const _deductionReasonsMy = [
    'ပျက်စီး/ကွဲအက်',
    'ပျောက်ဆုံး',
    'သက်တမ်းကုန် (Expired)',
    'ဆိုင်သုံး',
  ];

  static const _deductionReasonsEn = [
    'Damaged / Broken',
    'Lost / Missing',
    'Expired',
    'Shop use',
  ];

  @override
  void initState() {
    super.initState();
    _thresholdController = TextEditingController(
      text: formatQty(widget.item.lowStockThreshold),
    );
    _costController = TextEditingController(
      text: widget.item.costPrice.toString(),
    );
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _noteController.dispose();
    _thresholdController.dispose();
    _costController.dispose();
    super.dispose();
  }

  double get _computedSignedQty {
    final parsed = double.tryParse(_qtyController.text.trim()) ?? 0;
    if (parsed == 0) return 0;
    if (_type.isDeduction) return -parsed.abs();
    if (_type == StockAdjustmentType.purchaseReceive) return parsed.abs();
    return parsed;
  }

  void _submit(bool english) {
    final signed = _computedSignedQty;
    final newThreshold = double.tryParse(_thresholdController.text.trim());
    final newCost = widget.canEditCost
        ? int.tryParse(_costController.text.trim())
        : null;
    final thresholdChanged =
        newThreshold != null &&
        newThreshold >= 0 &&
        newThreshold != widget.item.lowStockThreshold;
    final costChanged =
        newCost != null && newCost >= 0 && newCost != widget.item.costPrice;
    if (signed == 0 && !thresholdChanged && !costChanged) {
      setState(
        () => _error = english
            ? 'Please enter a quantity or change alert/cost.'
            : 'အရေအတွက် ထည့်သွင်းပါ။',
      );
      return;
    }
    if (newThreshold != null && newThreshold < 0) {
      setState(
        () => _error = english
            ? 'Alert threshold cannot be negative.'
            : 'သတိပေးအဆင့်သည် 0 ထက် မနည်းရပါ။',
      );
      return;
    }
    if (newCost != null && newCost < 0) {
      setState(
        () => _error = english
            ? 'Cost price cannot be negative.'
            : 'အရင်းဈေးသည် 0 ထက် မနည်းရပါ။',
      );
      return;
    }
    Navigator.of(context).pop(
      _AdjustPayload(
        type: _type,
        signedQty: signed,
        note: _noteController.text.trim(),
        expiryDate: signed > 0 ? _expiryDate : null,
        newThreshold: newThreshold,
        newCostPrice: newCost,
      ),
    );
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final initial = _expiryDate ?? now.add(const Duration(days: 90));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 15),
    );
    if (picked != null && mounted) {
      setState(() => _expiryDate = picked);
    }
  }

  String _formatDate(DateTime d) {
    final local = d.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  Widget _buildStatChip({
    required String label,
    required String value,
    required Color valueColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: PosColors.textSecondary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final signed = _computedSignedQty;
    final nextBalance = widget.item.qtyOnHand + signed;
    final baseUnit = widget.item.baseUnitName;
    final isDeduction = _type.isDeduction;
    final accentColor = isDeduction ? PosColors.danger : PosColors.primary;
    final reasons = english ? _deductionReasonsEn : _deductionReasonsMy;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDeduction
                          ? PosColors.danger.withValues(alpha: 0.12)
                          : PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isDeduction
                          ? Icons.remove_circle_outline_rounded
                          : Icons.tune_rounded,
                      color: isDeduction
                          ? PosColors.danger
                          : PosColors.primaryDark,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english
                              ? 'Adjust Stock — ${widget.item.name}'
                              : '${widget.item.name} Stock ပြင်ဆင်ရန်',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.item.sku} · ${english ? 'Stock in / out / damage' : 'Stock အဝင် / အထွက် / ပျက်စီး ညှိနှိုင်းရန်'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Live stock preview strip
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildStatChip(
                            label: english ? 'Current stock' : 'လက်ရှိလက်ကျန်',
                            value:
                                '${formatQty(widget.item.qtyOnHand)} $baseUnit',
                            valueColor: PosColors.textPrimary,
                            bgColor: PosColors.surfaceMuted,
                          ),
                          if (signed != 0)
                            _buildStatChip(
                              label: english ? 'Change' : 'အပြောင်းအလဲ',
                              value:
                                  '${signed > 0 ? '+' : ''}${formatQty(signed)} $baseUnit',
                              valueColor: signed < 0
                                  ? PosColors.danger
                                  : PosColors.primaryDark,
                              bgColor: signed < 0
                                  ? PosColors.danger.withValues(alpha: 0.08)
                                  : PosColors.primaryLight.withValues(
                                      alpha: 0.45,
                                    ),
                            ),
                          _buildStatChip(
                            label: english ? 'New stock' : 'လက်ကျန်အသစ်',
                            value: '${formatQty(nextBalance)} $baseUnit',
                            valueColor: nextBalance <= 0
                                ? PosColors.danger
                                : PosColors.success,
                            bgColor: nextBalance <= 0
                                ? PosColors.danger.withValues(alpha: 0.08)
                                : PosColors.success.withValues(alpha: 0.08),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Section 1: Type & Quantity
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: accentColor,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Text(
                                  '1',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Adjustment Type & Quantity'
                                      : 'ပြင်ဆင်မှုအမျိုးအစားနှင့် အရေအတွက်',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: StockAdjustmentType.values.map((t) {
                              final selected = _type == t;
                              return ChoiceChip(
                                key: Key('adjust_type_${t.apiValue}'),
                                label: Text(t.label),
                                selected: selected,
                                selectedColor: t.isDeduction
                                    ? PosColors.danger.withValues(alpha: 0.14)
                                    : PosColors.primaryLight,
                                onSelected: (_) => setState(() {
                                  _type = t;
                                  _error = null;
                                }),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('adjust_qty_field'),
                            controller: _qtyController,
                            onChanged: (_) => setState(() => _error = null),
                            keyboardType: const TextInputType.numberWithOptions(
                              signed: true,
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: _type == StockAdjustmentType.adjustment
                                  ? (english
                                        ? 'Quantity change (+/- $baseUnit)'
                                        : 'အပြောင်းအလဲ အရေအတွက် (+/- $baseUnit)')
                                  : isDeduction
                                  ? (english
                                        ? 'Quantity to deduct ($baseUnit)'
                                        : 'နှုတ်မည့် အရေအတွက် ($baseUnit)')
                                  : (english
                                        ? 'Quantity to add ($baseUnit)'
                                        : 'ထပ်တိုးမည့် အရေအတွက် ($baseUnit)'),
                              suffixText: baseUnit,
                              prefixIcon: Icon(
                                isDeduction
                                    ? Icons.remove_circle_outline
                                    : Icons.add_circle_outline,
                                size: 20,
                                color: accentColor,
                              ),
                            ),
                          ),
                          if (isDeduction) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: reasons
                                  .map(
                                    (reason) => ActionChip(
                                      label: Text(reason),
                                      onPressed: () {
                                        _noteController.text = reason;
                                        setState(() {});
                                      },
                                    ),
                                  )
                                  .toList(),
                            ),
                          ] else if (_type == StockAdjustmentType.purchaseReceive ||
                              signed > 0) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: PosColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _expiryDate != null
                                      ? PosColors.primary.withValues(alpha: 0.45)
                                      : PosColors.border,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.event_available_outlined,
                                        size: 18,
                                        color: _expiryDate != null
                                            ? PosColors.primaryDark
                                            : PosColors.textSecondary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _expiryDate != null
                                              ? (english
                                                    ? 'Expiry Date: ${_formatDate(_expiryDate!)}'
                                                    : 'သက်တမ်းကုန်ရက်: ${_formatDate(_expiryDate!)}')
                                              : (english
                                                    ? 'Expiry Date (optional)'
                                                    : 'သက်တမ်းကုန်ရက် (ထည့်လိုပါက)'),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: _expiryDate != null
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: _expiryDate != null
                                                ? PosColors.primaryDark
                                                : PosColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                      if (_expiryDate != null)
                                        IconButton(
                                          key: const Key('clear_adjust_expiry_button'),
                                          tooltip: english ? 'Clear' : 'ရှင်းမည်',
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              setState(() => _expiryDate = null),
                                          icon: const Icon(Icons.close, size: 16),
                                        ),
                                      TextButton.icon(
                                        key: const Key('pick_adjust_expiry_button'),
                                        onPressed: _pickExpiryDate,
                                        icon: const Icon(
                                          Icons.calendar_today_outlined,
                                          size: 15,
                                        ),
                                        label: Text(
                                          _expiryDate == null
                                              ? (english ? 'Select' : 'ရွေးမည်')
                                              : (english ? 'Change' : 'ပြောင်းမည်'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final entry in [
                                        (days: 30, my: '+၁ လ', en: '+1m'),
                                        (days: 90, my: '+၃ လ', en: '+3m'),
                                        (days: 180, my: '+၆ လ', en: '+6m'),
                                        (days: 365, my: '+၁ နှစ်', en: '+1y'),
                                      ])
                                        ActionChip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text(
                                            english ? entry.en : entry.my,
                                            style: const TextStyle(fontSize: 11.5),
                                          ),
                                          onPressed: () {
                                            final now = DateTime.now();
                                            setState(
                                              () => _expiryDate = DateTime(
                                                now.year,
                                                now.month,
                                                now.day,
                                              ).add(Duration(days: entry.days)),
                                            );
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('adjust_note_field'),
                            controller: _noteController,
                            decoration: InputDecoration(
                              labelText: isDeduction
                                  ? (english
                                        ? 'Reason for damage / loss'
                                        : 'ပျက်စီး/ပျောက်ဆုံး အကြောင်းအရင်း')
                                  : (english
                                        ? 'Note'
                                        : 'မှတ်ချက်'),
                              prefixIcon: const Icon(
                                Icons.notes_outlined,
                                size: 20,
                              ),
                              isDense: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Section 2: Threshold & Cost (optional)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: PosColors.primary,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Text(
                                  '2',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Alert Level & Cost (Optional)'
                                      : 'သတိပေးအဆင့်နှင့် အရင်းဈေး (ပြင်လိုပါက)',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('adjust_threshold_field'),
                            controller: _thresholdController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Low-stock alert threshold ($baseUnit)'
                                  : 'Stock နည်းသတိပေးအဆင့် ($baseUnit)',
                              prefixIcon: const Icon(
                                Icons.notifications_active_outlined,
                                size: 20,
                              ),
                              isDense: true,
                            ),
                          ),
                          if (widget.canEditCost) ...[
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('adjust_cost_price_field'),
                              controller: _costController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: english
                                    ? 'Cost price / $baseUnit (MMK)'
                                    : '၁ $baseUnit အရင်းဈေး (ကျပ်)',
                                prefixIcon: const Icon(
                                  Icons.price_change_outlined,
                                  size: 20,
                                ),
                                isDense: true,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PosColors.danger.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: PosColors.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: PosColors.danger,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('confirm_adjust_button'),
                    onPressed: () => _submit(english),
                    icon: Icon(
                      isDeduction
                          ? Icons.remove_circle_outline
                          : Icons.save_outlined,
                      size: 18,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                    ),
                    label: Text(
                      isDeduction
                          ? (english ? 'Deduct Stock' : 'စာရင်းနှုတ်မည်')
                          : (english ? 'Save Changes' : 'သိမ်းဆည်းမည်'),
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
