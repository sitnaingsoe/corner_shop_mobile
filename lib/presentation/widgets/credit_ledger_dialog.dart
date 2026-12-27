import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/credit_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/utils/phone_validator.dart';
import '../providers/auth_provider.dart';
import '../providers/credit_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'date_filter_bar.dart';
import 'pos_ui_kit.dart';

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

  Future<void> _confirmDeleteCustomer(
    Customer customer,
    _CreditStrings s,
  ) async {
    final hasDebt = customer.creditBalance > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('confirm_delete_customer_dialog'),
        title: Text(s.deleteCustomerTitle),
        content: Text(
          hasDebt
              ? s.cannotDeleteIndebted(
                  customer.name,
                  formatMmk(customer.creditBalance),
                )
              : s.deleteCustomerBody(customer.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          if (!hasDebt)
            FilledButton(
              key: const Key('confirm_delete_customer_button'),
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
              child: Text(s.deleteAction),
            ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await ref
        .read(creditNotifierProvider.notifier)
        .deleteCustomer(customer.id);
    if (!mounted) return;
    final err = ref.read(creditNotifierProvider).errorMessage;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? s.deletedCustomer(customer.name)
              : (err ?? s.deleteFailed),
        ),
        backgroundColor: ok ? PosColors.primary : PosColors.danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(creditNotifierProvider);
    final notifier = ref.read(creditNotifierProvider.notifier);
    final canDeleteCustomer = ref.watch(
      authNotifierProvider.select(
        (a) => a.session?.role.canDeleteCustomer ?? false,
      ),
    );
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final s = _CreditStrings(english);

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
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final titleRow = Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: PosColors.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.account_balance_wallet_outlined,
                          color: PosColors.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  );
                  final addButton = FilledButton.tonalIcon(
                    key: const Key('add_customer_button'),
                    onPressed: _openAddCustomer,
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                    label: Text(s.addCustomer),
                  );
                  return Row(
                    children: [
                      Expanded(child: titleRow),
                      const SizedBox(width: 8),
                      addButton,
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _CreditStatTile(
                      icon: Icons.payments_outlined,
                      label: s.statReceivable,
                      value: formatMmk(state.totalReceivable),
                      color: PosColors.danger,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CreditStatTile(
                      icon: Icons.people_alt_outlined,
                      label: s.statIndebted,
                      value: s.count(state.indebtedCustomerCount),
                      color: PosColors.warning,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CreditStatTile(
                      icon: Icons.group_outlined,
                      label: s.statCustomers,
                      value: s.count(state.customers.length),
                      color: PosColors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: PosPillTabBar(
                    tabs: [
                      PosPillTab(
                        key: const Key('credit_tab_customers'),
                        icon: Icons.people_outline_rounded,
                        label: s.customersTab(state.customers.length),
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                      PosPillTab(
                        key: const Key('credit_tab_ledger'),
                        icon: Icons.receipt_long_outlined,
                        label: s.ledgerTab(state.ledger.length),
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_tabIndex == 0) ...[
                  TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: InputDecoration(
                      hintText: s.searchHint,
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      key: const Key('credit_filter_indebted'),
                      label: Text(s.filterIndebted),
                      selected: _indebtedOnly,
                      onSelected: (v) => setState(() => _indebtedOnly = v),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filteredCustomers.isEmpty
                        ? Center(
                            child: Text(
                              s.noMatchingCustomers,
                              style: const TextStyle(
                                color: PosColors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredCustomers.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final c = filteredCustomers[index];
                              return _CustomerCreditCard(
                                customer: c,
                                strings: s,
                                canDelete:
                                    canDeleteCustomer && c.id != 'cust-walkin',
                                onDelete: () => _confirmDeleteCustomer(c, s),
                                onRepay: () => _openRepayment(c),
                                onLedger: () {
                                  notifier.filterByCustomer(c.id);
                                  setState(() => _tabIndex = 1);
                                },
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
                          label: Text(
                            s.selectedCustomer(selectedCustomer.name),
                          ),
                          onDeleted: () => notifier.filterByCustomer(null),
                        ),
                      ),
                    ),
                  DateFilterBar(
                    keyPrefix: 'credit_ledger_date',
                    english: english,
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
                                ? s.noLedgerInRange
                                : s.noLedger,
                            style: const TextStyle(
                              color: PosColors.textSecondary,
                            ),
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: filteredLedger.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _LedgerEntryTile(
                          entry: filteredLedger[index],
                          strings: s,
                        ),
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

class _CreditStrings {
  const _CreditStrings(this.en);

  final bool en;

  String get title => en ? 'Credit' : 'အကြွေး';

  String subtitle(String total, int count) => en
      ? 'Total Receivable: $total • $count customers'
      : 'စုစုပေါင်း ရရန်ရှိငွေ: $total • $count ဦး';

  String count(int n) => en ? '$n' : '$n ဦး';

  String get addCustomer => en ? 'New Customer' : 'ဖောက်သည်အသစ်';
  String get statReceivable => en ? 'Receivable' : 'ရရန်ရှိငွေ';
  String get statIndebted => en ? 'In Debt' : 'အကြွေးရှိသူ';
  String get statCustomers => en ? 'Customers' : 'ဖောက်သည်စုစုပေါင်း';

  String customersTab(int n) =>
      en ? 'Customers ($n)' : 'ဖောက်သည်စာရင်း ($n)';

  String ledgerTab(int n) =>
      en ? 'Credit Ledger ($n)' : 'အကြွေးမှတ်တမ်း ($n)';

  String get searchHint => en
      ? 'Search customer name or phone...'
      : 'ဖောက်သည်အမည် သို့မဟုတ် ဖုန်းနံပါတ် ရှာပါ...';

  String get filterIndebted => en ? 'In debt only' : 'အကြွေးကျန်သာ';

  String get noMatchingCustomers =>
      en ? 'No matching customers.' : 'ကိုက်ညီသော ဖောက်သည် မတွေ့ပါ။';

  String get noPhone => en ? 'No phone' : 'ဖုန်းမရှိ';
  String get noLimit => en ? 'No limit' : 'ကန့်သတ်မထား';
  String get outstanding => en ? 'Outstanding' : 'အကြွေးကျန်';
  String get paid => en ? 'Paid' : 'ရှင်းပြီး';

  String outstandingBalance(String amount) =>
      en ? 'Outstanding: $amount' : 'အကြွေးကျန်: $amount';

  String get paidZero => en ? 'Paid (0 MMK)' : 'ကြွေးရှင်းပြီး (0 ကျပ်)';
  String get ledgerAction => en ? 'Ledger' : 'မှတ်တမ်း';
  String get repayAction => en ? 'Repay' : 'အကြွေးဆပ်မည်';
  String get deleteAction => en ? 'Delete' : 'ဖျက်မည်';
  String get deleteCustomerTitle => en ? 'Delete customer?' : 'ဖောက်သည် ဖျက်မလား?';
  String deleteCustomerBody(String name) => en
      ? 'Delete "$name"? Past receipts and credit history will be kept.'
      : '"$name" ကို စာရင်းမှ ဖျက်မည်လား? ယခင်ပြေစာနှင့် အကြွေးမှတ်တမ်းများ မပျက်ပါ။';
  String cannotDeleteIndebted(String name, String debt) => en
      ? '"$name" still owes $debt. Clear the outstanding balance before deleting.'
      : '"$name" တွင် အကြွေးကျန် $debt ရှိနေသဖြင့် ဖျက်၍ မရပါ။ အကြွေးအရင် ရှင်းလင်းပေးပါ။';
  String deletedCustomer(String name) =>
      en ? 'Deleted "$name".' : '"$name" ကို ဖျက်ပြီးပါပြီ။';
  String get deleteFailed =>
      en ? 'Could not delete customer.' : 'ဖောက်သည် ဖျက်၍ မရပါ။';

  String selectedCustomer(String name) =>
      en ? 'Customer: $name' : 'ဖောက်သည်: $name';

  String get noLedgerInRange => en
      ? 'No credit records in the selected dates.'
      : 'ရွေးထားသော ရက်အတွင်း အကြွေးမှတ်တမ်း မရှိပါ။';

  String get noLedger => en
      ? 'No credit / repayment records yet.'
      : 'အကြွေး မှတ်တမ်း မရှိသေးပါ။';

  String balanceAfter(String amount) =>
      en ? 'Balance $amount' : 'ကျန် $amount';

  String typeLabel(CreditTransactionType type) {
    if (!en) return type.label;
    return switch (type) {
      CreditTransactionType.creditSale => 'Credit Sale',
      CreditTransactionType.repayment => 'Repayment',
      CreditTransactionType.voidReversal => 'Void / Refund',
    };
  }

  String paymentLabel(PaymentMethod method) {
    if (!en) return method.label;
    return switch (method) {
      PaymentMethod.cash => 'Cash',
      PaymentMethod.mobileWallet => 'Mobile Wallet (KBZ/Wave)',
      PaymentMethod.card => 'Card',
      PaymentMethod.bankTransfer => 'Bank Transfer',
      PaymentMethod.credit => 'Credit',
    };
  }
}

class _CreditStatTile extends StatelessWidget {
  const _CreditStatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomerCreditCard extends StatelessWidget {
  const _CustomerCreditCard({
    required this.customer,
    required this.strings,
    required this.onRepay,
    required this.onLedger,
    this.canDelete = false,
    this.onDelete,
  });

  final Customer customer;
  final _CreditStrings strings;
  final VoidCallback onRepay;
  final VoidCallback onLedger;
  final bool canDelete;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final s = strings;
    final hasDebt = c.creditBalance > 0;
    final accent = hasDebt ? PosColors.danger : PosColors.success;
    final initial = c.name.trim().isEmpty
        ? '?'
        : c.name.trim().substring(0, 1).toUpperCase();
    final ratio = c.creditLimit > 0
        ? (c.creditBalance / c.creditLimit).clamp(0.0, 1.0)
        : null;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasDebt
              ? PosColors.danger.withValues(alpha: 0.28)
              : PosColors.border,
        ),
        boxShadow: PosShadows.subtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3.5, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(
                          Icons.phone_outlined,
                          size: 12,
                          color: PosColors.textMuted,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            '${c.phone ?? s.noPhone} • Limit: ${c.creditLimit > 0 ? formatMmk(c.creditLimit) : s.noLimit}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PosColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    hasDebt ? formatMmk(c.creditBalance) : '0 ကျပ်',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                  Text(
                    hasDebt ? s.outstanding : s.paid,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  hasDebt
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 15,
                  color: accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hasDebt
                        ? s.outstandingBalance(formatMmk(c.creditBalance))
                        : s.paidZero,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                if (ratio != null)
                  Text(
                    '${(ratio * 100).round()}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
              ],
            ),
          ),
          if (ratio != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 5,
                backgroundColor: PosColors.border,
                color: ratio >= 0.8 ? PosColors.danger : PosColors.primary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (canDelete && onDelete != null) ...[
                IconButton(
                  key: Key('delete_customer_${c.id}'),
                  tooltip: s.deleteAction,
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 19,
                    color: PosColors.danger,
                  ),
                ),
                const Spacer(),
              ],
              TextButton(
                key: Key('ledger_customer_${c.id}'),
                onPressed: onLedger,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(s.ledgerAction),
              ),
              if (hasDebt) ...[
                const SizedBox(width: 4),
                FilledButton.icon(
                  key: Key('repay_customer_${c.id}'),
                  onPressed: onRepay,
                  style: FilledButton.styleFrom(
                    backgroundColor: PosColors.primary,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.payments_outlined, size: 15),
                  label: Text(s.repayAction),
                ),
              ],
            ],
          ),
        ],
      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerEntryTile extends StatelessWidget {
  const _LedgerEntryTile({required this.entry, required this.strings});

  final CreditLedgerEntry entry;
  final _CreditStrings strings;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final isIncrease = entry.increasesDebt;
    final color = isIncrease ? PosColors.danger : PosColors.success;
    final sign = isIncrease ? '+' : '-';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
        boxShadow: PosShadows.card,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isIncrease
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        s.typeLabel(entry.type),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${formatDateTime(entry.createdAt)} • ${entry.actorName}'
                  '${entry.invoiceNumber != null ? ' • ${entry.invoiceNumber}' : ''}'
                  '${entry.paymentMethod != null ? ' • ${s.paymentLabel(entry.paymentMethod!)}' : ''}'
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
                s.balanceAfter(formatMmk(entry.balanceAfter)),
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

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: PosColors.surface,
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
                      color: PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.person_add_alt_1_outlined,
                      color: PosColors.primaryDark,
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
            const Divider(height: 1, color: PosColors.border),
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
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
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
