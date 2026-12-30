import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/cart_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/mmqr_profile_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'mmqr_payment_dialogs.dart';

class CheckoutOutcome {
  const CheckoutOutcome({
    required this.payments,
    this.customer,
    this.hasDelivery = false,
    this.deliveryAddress,
    this.deliveryDate,
  });

  final List<PaymentEntry> payments;
  final Customer? customer;
  final bool hasDelivery;
  final String? deliveryAddress;
  final DateTime? deliveryDate;
}

class CheckoutDialog extends ConsumerStatefulWidget {
  const CheckoutDialog({
    super.key,
    required this.totalDue,
    required this.isSubmitting,
    this.customers = const [],
    this.initialCustomer,
  });

  final int totalDue;
  final bool isSubmitting;
  final List<Customer> customers;
  final Customer? initialCustomer;

  @override
  ConsumerState<CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends ConsumerState<CheckoutDialog> {
  PaymentMethod _selectedMethod = PaymentMethod.cash;
  late final TextEditingController _amountController;
  final TextEditingController _referenceController = TextEditingController();
  final List<PaymentEntry> _splitPayments = [];
  Customer? _selectedCustomer;
  bool _enableDelivery = false;
  final TextEditingController _deliveryAddressController =
      TextEditingController();
  DateTime? _deliveryDate;

  @override
  void initState() {
    super.initState();
    _selectedCustomer = widget.initialCustomer;
    _amountController = TextEditingController(text: widget.totalDue.toString());
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _deliveryAddressController.dispose();
    super.dispose();
  }

  int get _enteredAmount => int.tryParse(_amountController.text.trim()) ?? 0;

  int get _alreadySplitTotal =>
      _splitPayments.fold<int>(0, (sum, p) => sum + p.amount);

  int get _splitCashTotal => _splitPayments
      .where((p) => p.method == PaymentMethod.cash)
      .fold<int>(0, (sum, p) => sum + p.amount);

  int get _splitNonCashTotal => _splitPayments
      .where((p) => p.method != PaymentMethod.cash)
      .fold<int>(0, (sum, p) => sum + p.amount);

  int get _cashTotalPreview =>
      _splitCashTotal +
      (_selectedMethod == PaymentMethod.cash ? _enteredAmount : 0);

  int get _nonCashTotalPreview =>
      _splitNonCashTotal +
      (_selectedMethod != PaymentMethod.cash ? _enteredAmount : 0);

  bool get _hasNonCashOverpayment => _nonCashTotalPreview > widget.totalDue;

  int get _totalPaidPreview => _alreadySplitTotal + _enteredAmount;

  int get _remainingDue =>
      (widget.totalDue - _totalPaidPreview).clamp(0, widget.totalDue);

  int get _changeDue {
    if (_cashTotalPreview <= 0 || _hasNonCashOverpayment) return 0;
    final diff = _totalPaidPreview - widget.totalDue;
    return diff > 0 ? diff : 0;
  }

  bool get _hasCreditPayment =>
      _selectedMethod == PaymentMethod.credit ||
      _splitPayments.any((p) => p.method == PaymentMethod.credit);

  void _setAmount(int value) {
    _amountController.text = value.toString();
    setState(() {});
  }

  void _addSplitPayment() {
    final amount = _enteredAmount;
    if (amount <= 0) return;
    if (_selectedMethod != PaymentMethod.cash &&
        _splitNonCashTotal + amount > widget.totalDue) {
      return;
    }

    setState(() {
      _splitPayments.add(
        PaymentEntry(
          method: _selectedMethod,
          amount: amount,
          referenceNo: _referenceController.text.trim().isEmpty
              ? null
              : _referenceController.text.trim(),
        ),
      );
      _referenceController.clear();
      final stillOwed = (widget.totalDue - _alreadySplitTotal).clamp(
        0,
        widget.totalDue,
      );
      _amountController.text = stillOwed > 0 ? stillOwed.toString() : '';
    });
  }

  void _applyPartialAndPutRestOnCredit() {
    final amount = _enteredAmount;
    if (amount <= 0 || _selectedMethod == PaymentMethod.credit) return;
    final stillOwedBefore = (widget.totalDue - _alreadySplitTotal).clamp(
      0,
      widget.totalDue,
    );
    if (amount >= stillOwedBefore) return;

    setState(() {
      _splitPayments.add(
        PaymentEntry(
          method: _selectedMethod,
          amount: amount,
          referenceNo: _referenceController.text.trim().isEmpty
              ? null
              : _referenceController.text.trim(),
        ),
      );
      _referenceController.clear();
      _selectedMethod = PaymentMethod.credit;
      final remainingForCredit = (widget.totalDue - _alreadySplitTotal).clamp(
        0,
        widget.totalDue,
      );
      _amountController.text = remainingForCredit.toString();
    });
  }

  void _completePayment() {
    final payments = List<PaymentEntry>.from(_splitPayments);
    if (_enteredAmount > 0) {
      payments.add(
        PaymentEntry(
          method: _selectedMethod,
          amount: _enteredAmount,
          referenceNo: _referenceController.text.trim().isEmpty
              ? null
              : _referenceController.text.trim(),
        ),
      );
    }

    final totalPaid = payments.fold<int>(0, (sum, p) => sum + p.amount);
    if (totalPaid < widget.totalDue) return;

    final nonCashTotal = payments
        .where((p) => p.method != PaymentMethod.cash)
        .fold<int>(0, (sum, p) => sum + p.amount);
    if (nonCashTotal > widget.totalDue) return;

    final usesCredit = payments.any((p) => p.method == PaymentMethod.credit);
    if (usesCredit && _selectedCustomer == null) return;

    Navigator.of(context).pop(
      CheckoutOutcome(
        payments: payments,
        customer: _selectedCustomer,
        hasDelivery: _enableDelivery,
        deliveryAddress: _enableDelivery
            ? _deliveryAddressController.text.trim()
            : null,
        deliveryDate: _enableDelivery ? _deliveryDate : null,
      ),
    );
  }

  Future<void> _openDynamicMmqr() async {
    final amount = _enteredAmount;
    if (amount <= 0 || _hasNonCashOverpayment) return;

    var profile = ref.read(mmqrProfileProvider);
    if (!profile.isConfigured) {
      final saved = await showMmqrSettingsDialog(context);
      if (!saved || !mounted) return;
      profile = ref.read(mmqrProfileProvider);
      if (!profile.isConfigured) return;
    }

    final initialRef = _referenceController.text.trim();
    final confirmedRef = await showDynamicMmqrDialog(
      context,
      profile: profile,
      amountMmk: amount,
      initialReference: initialRef.isNotEmpty ? initialRef : 'KBZPay',
    );
    if (confirmedRef == null || !mounted) return;

    _referenceController.text = confirmedRef;
    if (_totalPaidPreview >= widget.totalDue && !_hasNonCashOverpayment) {
      _completePayment();
    } else {
      _addSplitPayment();
    }
  }

  @override
  Widget build(BuildContext context) {
    final needsCustomer = _hasCreditPayment && _selectedCustomer == null;
    final canComplete =
        _totalPaidPreview >= widget.totalDue &&
        !_hasNonCashOverpayment &&
        (_enteredAmount > 0 || _splitPayments.isNotEmpty) &&
        !needsCustomer;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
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
                      'ငွေပေးချေမှု အတည်ပြုရန်',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PosColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'စုစုပေါင်း ကျသင့်ငွေ',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: PosColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatMmk(widget.totalDue),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: PosColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'ငွေပေးချေမည့် နည်းလမ်း',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [
                  PaymentMethod.cash,
                  PaymentMethod.mobileWallet,
                  PaymentMethod.credit,
                ].map((method) {
                  final selected = _selectedMethod == method;
                  return ChoiceChip(
                    key: Key('pay_method_${method.apiValue}'),
                    avatar: Icon(iconForPaymentMethod(method), size: 17),
                    label: Text(method.label),
                    selected: selected,
                    onSelected: (_) {
                      setState(() {
                        _selectedMethod = method;
                        if (method != PaymentMethod.cash) {
                          final remaining =
                              (widget.totalDue - _alreadySplitTotal).clamp(
                                0,
                                widget.totalDue,
                              );
                          if (_enteredAmount > remaining) {
                            _amountController.text = remaining > 0
                                ? remaining.toString()
                                : '';
                          }
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              if (_hasCreditPayment) ...[
                const SizedBox(height: 14),
                DropdownButtonFormField<Customer>(
                  key: const Key('credit_customer_dropdown'),
                  initialValue: _selectedCustomer,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('အကြွေးဝယ်သူ ရွေးချယ်ပါ'),
                    errorText: needsCustomer
                        ? 'အကြွေးရောင်းရန် ဝယ်သူရွေးချယ်ပါ'
                        : null,
                  ),
                  items: widget.customers
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(
                            '${c.name}${c.phone != null ? ' (${c.phone})' : ''}'
                            ' • ကျန် ${formatMmk(c.creditBalance)}'
                            '${c.creditLimit > 0 ? ' / ${formatMmk(c.creditLimit)}' : ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setState(() => _selectedCustomer = value),
                ),
                if (_selectedCustomer != null) ...[
                  const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      final c = _selectedCustomer!;
                      final creditPortion =
                          _splitPayments
                              .where((p) => p.method == PaymentMethod.credit)
                              .fold<int>(0, (s, p) => s + p.amount) +
                          (_selectedMethod == PaymentMethod.credit
                              ? _enteredAmount
                              : 0);
                      final projected = c.creditBalance + creditPortion;
                      final overLimit =
                          c.creditLimit > 0 && projected > c.creditLimit;
                      return Text(
                        overLimit
                            ? 'သတိပေးချက်: အကြွေးကန့်သတ်ချက် (${formatMmk(c.creditLimit)}) ကျော်လွန်နေပါသည်!'
                            : 'လက်ရှိအကြွေး: ${formatMmk(c.creditBalance)} → ပြီးနောက်: ${formatMmk(projected)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: overLimit
                              ? PosColors.danger
                              : PosColors.textSecondary,
                        ),
                      );
                    },
                  ),
                ],
              ],
              const SizedBox(height: 16),
              TextField(
                key: const Key('payment_amount_field'),
                controller: _amountController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: tr('ပေးချေငွေ ပမာဏ (ကျပ်)'),
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
              ),
              if (_selectedMethod == PaymentMethod.cash) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('အတိ'),
                      onPressed: () => _setAmount(
                        (widget.totalDue - _alreadySplitTotal).clamp(
                          0,
                          widget.totalDue,
                        ),
                      ),
                    ),
                    if (_splitPayments.isEmpty && widget.totalDue > 1)
                      ActionChip(
                        key: const Key('split_half_chip'),
                        label: const Text('တစ်ဝက် (50%)'),
                        onPressed: () => _setAmount(widget.totalDue ~/ 2),
                      ),
                    for (final preset in [5000, 10000, 20000, 50000])
                      ActionChip(
                        label: Text(formatMmk(preset)),
                        onPressed: () => _setAmount(preset),
                      ),
                  ],
                ),
              ] else if (_selectedMethod != PaymentMethod.credit) ...[
                if (_selectedMethod == PaymentMethod.mobileWallet) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final wallet in [
                        'KBZPay',
                        'WavePay',
                        'CB Pay',
                        'AYA Pay',
                      ])
                        ActionChip(
                          key: Key(
                            'digital_wallet_${wallet.replaceAll(' ', '')}',
                          ),
                          label: Text(wallet),
                          onPressed: () {
                            _referenceController.text = wallet;
                            setState(() {});
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('show_mmqr_qr_button'),
                    onPressed: _enteredAmount > 0 && !_hasNonCashOverpayment
                        ? _openDynamicMmqr
                        : null,
                    icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: PosColors.primaryDark,
                      side: const BorderSide(color: PosColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    label: Text(
                      ref.watch(mmqrProfileProvider).isConfigured
                          ? 'MMQR / KBZPay QR ပြမည် (${formatMmk(_enteredAmount)})'
                          : 'MMQR / KBZPay QR သတ်မှတ်ပြီး ပြမည်',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  key: const Key('payment_reference_field'),
                  controller: _referenceController,
                  decoration: InputDecoration(
                    labelText: tr('ပြေစာ/လွှဲပြောင်းအမှတ်'),
                    hintText: tr('ဥပမာ - KBZPay / 849201'),
                    prefixIcon: Icon(Icons.tag),
                  ),
                ),
              ],
              if (_splitPayments.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'ခွဲ၍ပေးချေထားသော စာရင်း',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                ...List.generate(_splitPayments.length, (i) {
                  final p = _splitPayments[i];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(iconForPaymentMethod(p.method), size: 18),
                    title: Text(p.method.label),
                    subtitle: p.referenceNo != null
                        ? Text('အမှတ်စဉ်: ${p.referenceNo}')
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatMmk(p.amount),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () {
                            setState(() {
                              _splitPayments.removeAt(i);
                              final stillOwed =
                                  (widget.totalDue - _alreadySplitTotal).clamp(
                                    0,
                                    widget.totalDue,
                                  );
                              _amountController.text = stillOwed > 0
                                  ? stillOwed.toString()
                                  : '';
                            });
                          },
                        ),
                      ],
                    ),
                  );
                }),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PosColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _hasNonCashOverpayment
                            ? 'ငွေသားပေးချေမှုအတွက်သာ အမ်းငွေတွက်ချက်နိုင်ပါသည်'
                            : _remainingDue > 0
                            ? 'ပေးရန်ကျန်ငွေ'
                            : _changeDue > 0
                            ? 'ပြန်အမ်းငွေ (ငွေသား)'
                            : 'ပြန်အမ်းငွေ',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: (_hasNonCashOverpayment || _remainingDue > 0)
                              ? PosColors.danger
                              : PosColors.success,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatMmk(
                        _hasNonCashOverpayment
                            ? (_nonCashTotalPreview - widget.totalDue)
                            : _remainingDue > 0
                            ? _remainingDue
                            : _changeDue,
                      ),
                      key: const Key('checkout_balance_or_change_value'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: (_hasNonCashOverpayment || _remainingDue > 0)
                            ? PosColors.danger
                            : PosColors.success,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (ref.watch(shopBusinessConfigProvider).features.depositDelivery) ...[
                Material(
                  color: PosColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: PosColors.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile.adaptive(
                        key: const Key('checkout_delivery_toggle'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: _enableDelivery,
                        onChanged: (v) => setState(() => _enableDelivery = v),
                        title: const Text(
                          'စရန် / ပို့ဆောင်မှု မှတ်တမ်းတင်မည်',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'ပို့ဆောင်မည့်လိပ်စာနှင့် စရန်ငွေ (30% / 50%) သတ်မှတ်ရန်',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      if (_enableDelivery) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ActionChip(
                              key: const Key('checkout_deposit_30'),
                              label: Text(
                                '30% စရန် (${formatMmk((widget.totalDue * 30) ~/ 100)})',
                              ),
                              onPressed: () =>
                                  _setAmount((widget.totalDue * 30) ~/ 100),
                            ),
                            ActionChip(
                              key: const Key('checkout_deposit_50'),
                              label: Text(
                                '50% စရန် (${formatMmk((widget.totalDue * 50) ~/ 100)})',
                              ),
                              onPressed: () =>
                                  _setAmount((widget.totalDue * 50) ~/ 100),
                            ),
                            OutlinedButton.icon(
                              key: const Key('checkout_delivery_date_button'),
                              onPressed: () async {
                                final now = DateTime.now();
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate:
                                      _deliveryDate ??
                                      now.add(const Duration(days: 3)),
                                  firstDate: now,
                                  lastDate: now.add(const Duration(days: 365)),
                                );
                                if (picked != null && mounted) {
                                  setState(() => _deliveryDate = picked);
                                }
                              },
                              icon: const Icon(Icons.event_outlined, size: 15),
                              label: Text(
                                _deliveryDate == null
                                    ? 'ပို့ရက်ရွေး'
                                    : '${_deliveryDate!.day}/${_deliveryDate!.month}/${_deliveryDate!.year}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('checkout_delivery_address_field'),
                          controller: _deliveryAddressController,
                          decoration: const InputDecoration(
                            labelText: 'ပို့ဆောင်မည့်လိပ်စာ / မှတ်ချက်',
                            prefixIcon: Icon(
                              Icons.local_shipping_outlined,
                              size: 18,
                            ),
                            isDense: true,
                          ),
                        ),
                      ],
                    ],
                  ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_selectedMethod != PaymentMethod.credit &&
                  _enteredAmount > 0 &&
                  _remainingDue > 0) ...[
                OutlinedButton.icon(
                  key: const Key('partial_credit_button'),
                  onPressed: _applyPartialAndPutRestOnCredit,
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PosColors.warning,
                    side: BorderSide(
                      color: PosColors.warning.withValues(alpha: 0.65),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  label: Text(
                    'တစ်စိတ်တစ်ပိုင်းပေး + ကျန် ${formatMmk(_remainingDue)} အကြွေးမှတ်',
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  if (_enteredAmount > 0 && _remainingDue > 0)
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('add_split_payment_button'),
                        onPressed: _addSplitPayment,
                        icon: const Icon(Icons.add, size: 18),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        label: const Text('ခွဲပေးထည့်မည်'),
                      ),
                    ),
                  if (_enteredAmount > 0 && _remainingDue > 0)
                    const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const Key('confirm_payment_button'),
                      onPressed: canComplete && !widget.isSubmitting
                          ? _completePayment
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'အရောင်းအတည်ပြုမည်',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
