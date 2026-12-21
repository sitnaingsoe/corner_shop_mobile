import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/credit_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../providers/credit_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'date_filter_bar.dart';

class CreditLedgerPage extends ConsumerStatefulWidget {
  const CreditLedgerPage({super.key});

  @override
  ConsumerState<CreditLedgerPage> createState() => _CreditLedgerPageState();
}

class _CreditLedgerPageState extends ConsumerState<CreditLedgerPage> {
  int _tabIndex = 0;
  String _search = '';
  bool _indebtedOnly = false;
  DateFilterSelection _ledgerDateFilter = const DateFilterSelection.all();

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(creditNotifierProvider.notifier).refreshCreditState(),
    );
  }

  Future<void> _openAddCustomer() async {
    await showDialog<Customer>(
      context: context,
      builder: (_) => const CreateCustomerDialog(),
    );
  }

  Future<void> _openRepayment(Customer customer) async {
    await showDialog<CreditLedgerEntry>(
      context: context,
      builder: (_) => RecordRepaymentDialog(customer: customer),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(creditNotifierProvider);
    final notifier = ref.read(creditNotifierProvider.notifier);

    final filteredCustomers = state.customers.where((c) {
      if (_indebtedOnly && c.creditBalance <= 0) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          (c.phone?.toLowerCase().contains(q) ?? false);
    }).toList()..sort((a, b) => b.creditBalance.compareTo(a.creditBalance));

    final selectedCustomer = state.selectedCustomerId == null
        ? null
        : state.customers.cast<Customer?>().firstWhere(
            (c) => c?.id == state.selectedCustomerId,
            orElse: () => null,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final titleRow = Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: PosColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'အကြွေးစာရင်း (Credit / Debt Tracking)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'စုစုပေါင်း ရရန်ရှိငွေ: ${formatMmk(state.totalReceivable)} • ${state.indebtedCustomerCount} ဦး',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final addButton = FilledButton.tonalIcon(
                key: const Key('add_customer_button'),
                onPressed: _openAddCustomer,
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                label: const Text('ဖောက်သည်အသစ်'),
              );
              if (constraints.maxWidth < 540) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [titleRow, const SizedBox(height: 8), addButton],
                );
              }
              return Row(
                children: [
                  Expanded(child: titleRow),
                  const SizedBox(width: 8),
                  addButton,
                ],
              );
            },
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        key: const Key('credit_tab_customers'),
                        label: Text(
                          'ဖောက်သည်စာရင်း (${state.customers.length})',
                        ),
                        selected: _tabIndex == 0,
                        onSelected: (_) => setState(() => _tabIndex = 0),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('credit_tab_ledger'),
                        label: Text('အကြွေးမှတ်တမ်း (${state.ledger.length})'),
                        selected: _tabIndex == 1,
                        onSelected: (_) => setState(() => _tabIndex = 1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_tabIndex == 0) ...[
                  TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(
                      hintText: 'ဖောက်သည်အမည် သို့မဟုတ် ဖုန်းနံပါတ် ရှာပါ...',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      key: const Key('credit_filter_indebted'),
                      label: const Text('အကြွေးကျန်သာ'),
                      selected: _indebtedOnly,
                      onSelected: (v) => setState(() => _indebtedOnly = v),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filteredCustomers.isEmpty
                        ? const Center(
                            child: Text(
                              'ကိုက်ညီသော ဖောက်သည် မတွေ့ပါ။',
                              style: TextStyle(color: PosColors.textSecondary),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredCustomers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final c = filteredCustomers[index];
                              final hasDebt = c.creditBalance > 0;
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: PosColors.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: PosColors.border),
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
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '${c.phone ?? 'ဖုန်းမရှိ'} • Limit: ${c.creditLimit > 0 ? formatMmk(c.creditLimit) : 'ကန့်သတ်မထား'}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: PosColors.textSecondary,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            hasDebt
                                                ? 'အကြွေးကျန်: ${formatMmk(c.creditBalance)}'
                                                : 'ကြွေးရှင်းပြီး (0 ကျပ်)',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: hasDebt
                                                  ? PosColors.danger
                                                  : PosColors.success,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        if (hasDebt)
                                          FilledButton(
                                            key: Key('repay_customer_${c.id}'),
                                            onPressed: () => _openRepayment(c),
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  PosColors.primary,
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            child: const Text('အကြွေးဆပ်မည်'),
                                          ),
                                        TextButton(
                                          key: Key('ledger_customer_${c.id}'),
                                          onPressed: () {
                                            notifier.filterByCustomer(c.id);
                                            setState(() => _tabIndex = 1);
                                          },
                                          style: TextButton.styleFrom(
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                          child: const Text('မှတ်တမ်း'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ] else ...[
                  if (selectedCustomer != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: InputChip(
                          label: Text('ဖောက်သည်: ${selectedCustomer.name}'),
                          onDeleted: () => notifier.filterByCustomer(null),
                        ),
                      ),
                    ),
                  DateFilterBar(
                    keyPrefix: 'credit_ledger_date',
                    value: _ledgerDateFilter,
                    onChanged: (next) =>
                        setState(() => _ledgerDateFilter = next),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: () {
                      final filteredLedger = state.ledger
                          .where((e) => _ledgerDateFilter.matches(e.createdAt))
                          .toList();
                      if (filteredLedger.isEmpty) {
                        return Center(
                          child: Text(
                            _ledgerDateFilter.isActive
                                ? 'ရွေးထားသော ရက်အတွင်း အကြွေးမှတ်တမ်း မရှိပါ။'
                                : 'အကြွေး / ပြန်ဆပ်မှု မှတ်တမ်း မရှိသေးပါ။',
                            style: const TextStyle(
                              color: PosColors.textSecondary,
                            ),
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: filteredLedger.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) =>
                            _LedgerEntryTile(entry: filteredLedger[index]),
                      );
                    }(),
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

class _LedgerEntryTile extends StatelessWidget {
  const _LedgerEntryTile({required this.entry});

  final CreditLedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final isIncrease = entry.increasesDebt;
    final color = isIncrease ? PosColors.danger : PosColors.success;
    final sign = isIncrease ? '+' : '-';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              entry.type.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.customerName,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${formatDateTime(entry.createdAt)} • ${entry.actorName}'
                  '${entry.invoiceNumber != null ? ' • ${entry.invoiceNumber}' : ''}'
                  '${entry.paymentMethod != null ? ' • ${entry.paymentMethod!.label}' : ''}'
                  '${entry.referenceNo != null ? ' (${entry.referenceNo})' : ''}'
                  '${entry.note != null ? ' • ${entry.note}' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$sign${formatMmk(entry.amount)}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              Text(
                'ကျန် ${formatMmk(entry.balanceAfter)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: PosColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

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
                  labelText: 'ပြန်ဆပ်ငွေ ပမာဏ (ကျပ်) *',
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
                  return ChoiceChip(
                    key: Key('repay_method_${m.apiValue}'),
                    avatar: Icon(iconForPaymentMethod(m), size: 16),
                    label: Text(m.label),
                    selected: _method == m,
                    onSelected: (_) => setState(() => _method = m),
                  );
                }).toList(),
              ),
              if (_method != PaymentMethod.cash) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('repayment_ref_field'),
                  controller: _refController,
                  decoration: const InputDecoration(
                    labelText: 'ပြေစာ/လွှဲပြောင်းအမှတ် (KBZPay/Wave)',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                key: const Key('repayment_note_field'),
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'မှတ်ချက် (ထည့်လိုပါက)',
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PosColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.border),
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

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final limit = int.tryParse(_limitController.text.trim()) ?? 0;
    if (name.isEmpty) {
      setState(() => _error = 'ဖောက်သည်အမည် ထည့်သွင်းပါ။');
      return;
    }
    if (limit < 0) {
      setState(() => _error = 'အကြွေးကန့်သတ်ချက် 0 ထက် မနည်းရပါ။');
      return;
    }
    setState(() => _error = null);
    final created = await ref
        .read(creditNotifierProvider.notifier)
        .createCustomer(
          name: name,
          phone: _phoneController.text.trim(),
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
    final submitting = ref.watch(
      creditNotifierProvider.select((s) => s.isSubmitting),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
                      'အကြွေးဝယ်သူ / ဖောက်သည်အသစ်',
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
              TextField(
                key: const Key('customer_name_field'),
                controller: _nameController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'ဖောက်သည်အမည် *',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('customer_phone_field'),
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'ဖုန်းနံပါတ် (ထည့်လိုပါက)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('customer_limit_field'),
                controller: _limitController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'အကြွေးကန့်သတ်ချက် (Credit Limit - ကျပ်)',
                  hintText: '0 = ကန့်သတ်မထား',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('confirm_create_customer_button'),
                onPressed: submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('သိမ်းဆည်းမည်'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
