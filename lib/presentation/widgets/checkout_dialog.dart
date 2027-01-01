import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/cart_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/credit_provider.dart';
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
  late List<Customer> _customers;
  Customer? _selectedCustomer;
  bool _enableDelivery = false;
  final TextEditingController _deliveryAddressController =
      TextEditingController();
  DateTime? _deliveryDate;

  @override
  void initState() {
    super.initState();
    _customers = List<Customer>.from(widget.customers);
    _selectedCustomer = widget.initialCustomer?.id == 'cust-walkin'
        ? null
        : widget.initialCustomer;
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
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;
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
                _buildCreditCustomerSection(
                  english: isEnglish,
                  needsCustomer: needsCustomer,
                ),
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
                        foregroundColor: Colors.white,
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

  List<Customer> get _selectableCreditCustomers {
    final nonWalkIn = _customers.where((c) => c.id != 'cust-walkin').toList();
    return nonWalkIn.isNotEmpty ? nonWalkIn : _customers;
  }

  Future<void> _openCreditCustomerPicker() async {
    final picked = await showDialog<Customer>(
      context: context,
      builder: (_) => _CreditCustomerPickerDialog(
        customers: _selectableCreditCustomers,
        selectedCustomer: _selectedCustomer,
        onCreateNew: () => _openQuickAddCustomer(applySelection: false),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        if (!_customers.any((c) => c.id == picked.id)) {
          _customers = [picked, ..._customers];
        }
        _selectedCustomer = picked;
      });
    }
  }

  Future<Customer?> _openQuickAddCustomer({bool applySelection = true}) async {
    final created = await showDialog<Customer>(
      context: context,
      builder: (_) => const _QuickAddCreditCustomerDialog(),
    );
    if (created != null && mounted && applySelection) {
      setState(() {
        if (!_customers.any((c) => c.id == created.id)) {
          _customers = [created, ..._customers];
        }
        _selectedCustomer = created;
      });
    }
    return created;
  }

  Widget _buildCreditCustomerSection({
    required bool english,
    required bool needsCustomer,
  }) {
    final selected = _selectedCustomer;
    final creditPortion =
        _splitPayments
            .where((p) => p.method == PaymentMethod.credit)
            .fold<int>(0, (s, p) => s + p.amount) +
        (_selectedMethod == PaymentMethod.credit ? _enteredAmount : 0);
    final projected = (selected?.creditBalance ?? 0) + creditPortion;
    final overLimit =
        selected != null &&
        selected.creditLimit > 0 &&
        projected > selected.creditLimit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Material(
                color: selected != null
                    ? PosColors.primarySoftOf(context)
                    : PosColors.surfaceOf(context),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: const Key('credit_customer_dropdown'),
                  onTap: _openCreditCustomerPicker,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: needsCustomer
                            ? PosColors.danger
                            : overLimit
                            ? PosColors.danger
                            : selected != null
                            ? PosColors.primary.withValues(alpha: 0.5)
                            : PosColors.borderOf(context),
                        width: needsCustomer || overLimit ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: selected != null
                                ? PosColors.primaryLightOf(context)
                                : PosColors.surfaceMutedOf(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            selected != null
                                ? Icons.person_rounded
                                : Icons.person_search_outlined,
                            size: 19,
                            color: selected != null
                                ? PosColors.primary
                                : PosColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: selected == null
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      english
                                          ? 'Select credit customer *'
                                          : 'အကြွေးဝယ်သူ ရွေးချယ်ပါ *',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: needsCustomer
                                            ? PosColors.danger
                                            : PosColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      english
                                          ? 'Tap to search by name or phone'
                                          : 'အမည် သို့မဟုတ် ဖုန်းဖြင့် ရှာရွေးရန် နှိပ်ပါ',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PosColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${selected.name}${selected.phone != null ? ' (${selected.phone})' : ''}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      english
                                          ? 'Debt: ${formatMmk(selected.creditBalance)} → After: ${formatMmk(projected)}'
                                          : 'လက်ရှိအကြွေး: ${formatMmk(selected.creditBalance)} → ပြီးနောက်: ${formatMmk(projected)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: overLimit
                                            ? PosColors.danger
                                            : PosColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: PosColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: const Key('checkout_add_credit_customer_button'),
              tooltip: english ? 'New customer' : 'ဖောက်သည်အသစ်',
              onPressed: _openQuickAddCustomer,
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
            ),
          ],
        ),
        if (overLimit) ...[
          const SizedBox(height: 6),
          Text(
            english
                ? 'Warning: Exceeds credit limit (${formatMmk(selected.creditLimit)})!'
                : 'သတိပေးချက်: အကြွေးကန့်သတ်ချက် (${formatMmk(selected.creditLimit)}) ကျော်လွန်နေပါသည်!',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: PosColors.danger,
            ),
          ),
        ],
      ],
    );
  }
}

class _CreditCustomerPickerDialog extends StatefulWidget {
  const _CreditCustomerPickerDialog({
    required this.customers,
    required this.selectedCustomer,
    required this.onCreateNew,
  });

  final List<Customer> customers;
  final Customer? selectedCustomer;
  final Future<Customer?> Function() onCreateNew;

  @override
  State<_CreditCustomerPickerDialog> createState() =>
      _CreditCustomerPickerDialogState();
}

class _CreditCustomerPickerDialogState
    extends State<_CreditCustomerPickerDialog> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final english = appLanguageListenable.value == AppLanguage.en;
    final q = _query.trim().toLowerCase();
    final filtered = widget.customers.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          (c.phone?.toLowerCase().contains(q) ?? false);
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.people_outline_rounded,
                    color: PosColors.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      english ? 'Select Credit Customer' : 'အကြွေးဝယ်သူ ရွေးချယ်ပါ',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('picker_new_credit_customer_button'),
                    onPressed: () async {
                      final created = await widget.onCreateNew();
                      if (created != null && context.mounted) {
                        Navigator.of(context).pop(created);
                      }
                    },
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                    label: Text(english ? 'New' : 'အသစ်'),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('credit_customer_search_field'),
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: english
                      ? 'Search customer name or phone...'
                      : 'ဖောက်သည်အမည် သို့မဟုတ် ဖုန်းနံပါတ် ရှာပါ...',
                  prefixIcon: const Icon(Icons.search, size: 19),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close, size: 18),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    english
                        ? 'No matching customers.'
                        : 'ကိုက်ညီသော ဖောက်သည် မတွေ့ပါ။',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: PosColors.textSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final c = filtered[index];
                      final isSelected = widget.selectedCustomer?.id == c.id;
                      return Material(
                        color: isSelected
                            ? PosColors.primarySoftOf(context)
                            : PosColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.of(context).pop(c),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? PosColors.primary
                                    : PosColors.borderOf(context),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${c.phone ?? (english ? 'No phone' : 'ဖုန်းမရှိ')}'
                                        ' • ${english ? 'Debt' : 'ကျန်'} ${formatMmk(c.creditBalance)}'
                                        '${c.creditLimit > 0 ? ' / ${formatMmk(c.creditLimit)}' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: PosColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: PosColors.primary,
                                    size: 20,
                                  ),
                              ],
                            ),
                          ),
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

class _QuickAddCreditCustomerDialog extends ConsumerStatefulWidget {
  const _QuickAddCreditCustomerDialog();

  @override
  ConsumerState<_QuickAddCreditCustomerDialog> createState() =>
      _QuickAddCreditCustomerDialogState();
}

class _QuickAddCreditCustomerDialogState
    extends ConsumerState<_QuickAddCreditCustomerDialog> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _limitCtrl = TextEditingController(text: '0');
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _limitCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(bool english) async {
    if (_submitting) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(
        () => _error = english
            ? 'Enter customer name.'
            : 'ဖောက်သည်အမည် ထည့်သွင်းပါ။',
      );
      return;
    }
    final limit = int.tryParse(_limitCtrl.text.trim()) ?? 0;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final saved = await ref
        .read(creditNotifierProvider.notifier)
        .createCustomer(
          name: name,
          phone: _phoneCtrl.text.trim().isEmpty
              ? null
              : _phoneCtrl.text.trim(),
          creditLimit: limit < 0 ? 0 : limit,
        );
    if (!mounted) return;
    if (saved == null) {
      final errMsg =
          ref.read(creditNotifierProvider).errorMessage ??
          (english
              ? 'Could not add customer.'
              : 'ဖောက်သည် ထည့်သွင်း၍ မရပါ။');
      setState(() {
        _submitting = false;
        _error = errMsg;
      });
      return;
    }
    Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final isDark = PosColors.isDark(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: PosColors.surfaceOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
              decoration: BoxDecoration(
                color: PosColors.cardOf(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: PosColors.primaryLightOf(context),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      Icons.person_add_alt_1_outlined,
                      color: isDark
                          ? PosColors.darkPrimary
                          : PosColors.primaryDark,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      english ? 'New Credit Customer' : 'အကြွေးဝယ်သူ အသစ်',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: PosColors.cardOf(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: PosColors.borderOf(context)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: const Key('checkout_new_customer_name'),
                        controller: _nameCtrl,
                        autofocus: true,
                        enabled: !_submitting,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Customer name *'
                              : 'ဖောက်သည်အမည် *',
                          prefixIcon: const Icon(
                            Icons.person_outline_rounded,
                            size: 20,
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('checkout_new_customer_phone'),
                        controller: _phoneCtrl,
                        enabled: !_submitting,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Phone (optional)'
                              : 'ဖုန်းနံပါတ် (ထည့်လိုပါက)',
                          prefixIcon: const Icon(
                            Icons.phone_outlined,
                            size: 20,
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('checkout_new_customer_limit'),
                        controller: _limitCtrl,
                        enabled: !_submitting,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Credit limit (MMK, 0 = no limit)'
                              : 'အကြွေးကန့်သတ်ချက် (0 = ကန့်သတ်မထား)',
                          prefixIcon: const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 20,
                          ),
                          isDense: true,
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.danger.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: PosColors.danger.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: PosColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: PosColors.cardOf(context),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('checkout_save_new_customer_button'),
                    onPressed: _submitting ? null : () => _save(english),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('သိမ်းဆည်းမည်'),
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
