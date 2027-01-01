part of '../credit_ledger_dialog.dart';

class RecordRepaymentDialog extends ConsumerStatefulWidget {
  const RecordRepaymentDialog({super.key, required this.customer});

  final Customer customer;

  @override
  ConsumerState<RecordRepaymentDialog> createState() =>
      _RecordRepaymentDialogState();
}

class _RecordRepaymentDialogState extends ConsumerState<RecordRepaymentDialog> {
  late final TextEditingController _amountController;
  final _refController = TextEditingController();
  final _noteController = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;
  String? _error;

  static const _repaymentMethods = [
    PaymentMethod.cash,
    PaymentMethod.mobileWallet,
    PaymentMethod.bankTransfer,
    PaymentMethod.card,
  ];

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.customer.creditBalance.toString(),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _refController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = int.tryParse(_amountController.text.trim()) ?? 0;
    if (amount <= 0) {
      setState(() => _error = 'ပြန်ဆပ်ငွေပမာဏ 0 ထက် ကြီးရပါမည်။');
      return;
    }
    if (amount > widget.customer.creditBalance) {
      setState(
        () => _error =
            'လက်ရှိအကြွေးကျန် (${formatMmk(widget.customer.creditBalance)}) ထက် မကျော်ရပါ။',
      );
      return;
    }
    setState(() => _error = null);
    final entry = await ref
        .read(creditNotifierProvider.notifier)
        .recordRepayment(
          customerId: widget.customer.id,
          amount: amount,
          paymentMethod: _method,
          referenceNo: _refController.text.trim(),
          note: _noteController.text.trim(),
        );
    if (!mounted) return;
    if (entry != null) {
      Navigator.of(context).pop(entry);
    } else {
      setState(() {
        _error =
            ref.read(creditNotifierProvider).errorMessage ??
            'မှတ်တမ်းတင်၍ မရပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final submitting = ref.watch(
      creditNotifierProvider.select((s) => s.isSubmitting),
    );
    final debt = widget.customer.creditBalance;
    final entered = int.tryParse(_amountController.text.trim()) ?? 0;
    final remainingAfter = (debt - entered).clamp(0, debt);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: PosColors.cardOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'အကြွေးပြန်ဆပ် မှတ်တမ်းတင်ရန်',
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
              Text(
                '${widget.customer.name} • လက်ရှိအကြွေးကျန်: ${formatMmk(debt)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PosColors.danger,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('repayment_amount_field'),
                controller: _amountController,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() => _error = null),
                decoration: InputDecoration(
                  labelText: tr('ပြန်ဆပ်ငွေ ပမာဏ (ကျပ်) *'),
                  prefixIcon: const Icon(Icons.payments_outlined),
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('အပြည့်ဆပ်မည်'),
                    onPressed: () =>
                        setState(() => _amountController.text = '$debt'),
                  ),
                  if (debt > 1)
                    ActionChip(
                      label: const Text('တစ်ဝက် (50%)'),
                      onPressed: () => setState(
                        () => _amountController.text = '${debt ~/ 2}',
                      ),
                    ),
                  for (final preset in [5000, 10000, 20000])
                    if (preset <= debt)
                      ActionChip(
                        label: Text(formatMmk(preset)),
                        onPressed: () =>
                            setState(() => _amountController.text = '$preset'),
                      ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'ငွေလက်ခံသည့် နည်းလမ်း',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _repaymentMethods.map((m) {
                  final selected = _method == m;
                  return ChoiceChip(
                    key: Key('repay_method_${m.apiValue}'),
                    avatar: Icon(iconForPaymentMethod(m), size: 16),
                    label: Text(m.label),
                    selected: selected,
                    backgroundColor: PosColors.surfaceMutedOf(context),
                    selectedColor: PosColors.primaryLightOf(context),
                    side: BorderSide(
                      color: selected
                          ? PosColors.primary.withValues(alpha: 0.4)
                          : PosColors.borderOf(context),
                    ),
                    onSelected: (_) => setState(() => _method = m),
                  );
                }).toList(),
              ),
              if (_method != PaymentMethod.cash) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('repayment_ref_field'),
                  controller: _refController,
                  decoration: InputDecoration(
                    labelText: tr('ပြေစာ/လွှဲပြောင်းအမှတ် (KBZPay/Wave)'),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                key: const Key('repayment_note_field'),
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: tr('မှတ်ချက်'),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PosColors.surfaceOf(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.borderOf(context)),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ဆပ်ပြီးနောက် ကျန်ရှိမည့်အကြွေး',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatMmk(remainingAfter),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: remainingAfter == 0
                            ? PosColors.success
                            : PosColors.danger,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('confirm_repayment_button'),
                onPressed: submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text(
                  'အကြွေးပြန်ဆပ်မှု သိမ်းဆည်းမည်',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CreateCustomerDialog extends ConsumerStatefulWidget {
  const CreateCustomerDialog({super.key});

  @override
  ConsumerState<CreateCustomerDialog> createState() =>
      _CreateCustomerDialogState();
}

class _CreateCustomerDialogState extends ConsumerState<CreateCustomerDialog> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _limitController = TextEditingController(text: '100000');
  String? _error;
  String? _phoneError;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final limit = int.tryParse(_limitController.text.trim()) ?? 0;
    if (name.isEmpty) {
      setState(() {
        _error = 'ဖောက်သည်အမည် ထည့်သွင်းပါ။';
        _phoneError = null;
      });
      return;
    }
    final phoneValidation = PhoneValidator.validateOptional(phone);
    if (phoneValidation != null) {
      setState(() {
        _error = null;
        _phoneError = phoneValidation;
      });
      return;
    }
    if (limit < 0) {
      setState(() {
        _error = 'အကြွေးကန့်သတ်ချက် 0 ထက် မနည်းရပါ။';
        _phoneError = null;
      });
      return;
    }
    setState(() {
      _error = null;
      _phoneError = null;
    });
    final created = await ref
        .read(creditNotifierProvider.notifier)
        .createCustomer(
          name: name,
          phone: phone,
          creditLimit: limit,
        );
    if (!mounted) return;
    if (created != null) {
      Navigator.of(context).pop(created);
    } else {
      setState(() {
        _error =
            ref.read(creditNotifierProvider).errorMessage ??
            'ဖောက်သည် ထည့်သွင်း၍ မရပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final submitting = ref.watch(
      creditNotifierProvider.select((s) => s.isSubmitting),
    );
    const limitPresets = [0, 50000, 100000, 300000];

    final isDark = PosColors.isDark(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: PosColors.surfaceOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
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
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: PosColors.primaryLightOf(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.person_add_alt_1_outlined,
                      color: isDark
                          ? PosColors.darkPrimary
                          : PosColors.primaryDark,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ဖောက်သည်အသစ်',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          english
                              ? 'Add customer info & credit limit'
                              : 'ဖောက်သည်အချက်အလက်နှင့် အကြွေးကန့်သတ်ချက် ထည့်ပါ',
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
                    onPressed: submitting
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: PosColors.cardOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.borderOf(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            key: const Key('customer_name_field'),
                            controller: _nameController,
                            autofocus: true,
                            onChanged: (_) {
                              if (_error != null) setState(() => _error = null);
                            },
                            decoration: InputDecoration(
                              labelText: tr('ဖောက်သည်အမည် *'),
                              prefixIcon: const Icon(
                                Icons.person_outline_rounded,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('customer_phone_field'),
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            onChanged: (_) {
                              if (_phoneError != null) {
                                setState(() => _phoneError = null);
                              }
                            },
                            decoration: InputDecoration(
                              labelText: tr('ဖုန်းနံပါတ်'),
                              hintText: '09123456789',
                              prefixIcon: const Icon(
                                Icons.phone_outlined,
                                size: 20,
                              ),
                              errorText: _phoneError == null
                                  ? null
                                  : tr(_phoneError!),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('customer_limit_field'),
                            controller: _limitController,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: tr('အကြွေးကန့်သတ်ချက် (ကျပ်)'),
                              hintText: tr('0 = ကန့်သတ်မထား'),
                              prefixIcon: const Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: limitPresets.map((preset) {
                              final current =
                                  int.tryParse(_limitController.text.trim()) ??
                                  0;
                              final selected = current == preset;
                              return ChoiceChip(
                                label: Text(
                                  preset == 0
                                      ? (english ? 'Unlimited' : 'ကန့်သတ်မထား')
                                      : formatMmk(preset),
                                ),
                                selected: selected,
                                backgroundColor: PosColors.surfaceMutedOf(
                                  context,
                                ),
                                selectedColor: PosColors.primaryLightOf(
                                  context,
                                ),
                                side: BorderSide(
                                  color: selected
                                      ? PosColors.primary.withValues(alpha: 0.4)
                                      : PosColors.borderOf(context),
                                ),
                                onSelected: (_) {
                                  _limitController.text = preset.toString();
                                  setState(() => _error = null);
                                },
                              );
                            }).toList(),
                          ),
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
            Divider(height: 1, color: PosColors.borderOf(context)),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: PosColors.cardOf(context),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('confirm_create_customer_button'),
                    onPressed: submitting ? null : _submit,
                    icon: submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.person_add_outlined, size: 18),
                    label: Text(submitting ? 'သိမ်းနေသည်...' : 'သိမ်းဆည်းမည်'),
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
