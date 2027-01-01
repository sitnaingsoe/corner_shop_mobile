import 'package:flutter/services.dart';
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

part 'credit/credit_cards_and_tiles.dart';
part 'credit/credit_action_dialogs.dart';
part 'credit/customer_credit_detail_dialog.dart';

class CreditLedgerPage extends ConsumerStatefulWidget {
  const CreditLedgerPage({super.key});

  @override
  ConsumerState<CreditLedgerPage> createState() => _CreditLedgerPageState();
}

class _CreditLedgerPageState extends ConsumerState<CreditLedgerPage> {
  int _tabIndex = 0;
  String _search = '';
  bool _indebtedOnly = false;
  bool _sortByName = false;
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

  Future<void> _openCustomerDetail(Customer customer) async {
    await showDialog<void>(
      context: context,
      builder: (_) => CustomerCreditDetailDialog(
        customerId: customer.id,
        onRepay: _openRepayment,
      ),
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
    }).toList()
      ..sort(
        (a, b) => _sortByName
            ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
            : b.creditBalance.compareTo(a.creditBalance),
      );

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
                  final ledgerToggleButton = IconButton.outlined(
                    key: const Key('credit_tab_ledger'),
                    tooltip: _tabIndex == 1
                        ? s.customersTab
                        : s.ledgerTab(state.ledger.length),
                    onPressed: () =>
                        setState(() => _tabIndex = _tabIndex == 1 ? 0 : 1),
                    icon: Icon(
                      _tabIndex == 1
                          ? Icons.people_outline_rounded
                          : Icons.receipt_long_outlined,
                      size: 20,
                    ),
                  );
                  final addButton = IconButton.filledTonal(
                    key: const Key('add_customer_button'),
                    tooltip: s.addCustomer,
                    onPressed: _openAddCustomer,
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
                  );
                  return Row(
                    children: [
                      Expanded(child: titleRow),
                      const SizedBox(width: 6),
                      ledgerToggleButton,
                      const SizedBox(width: 6),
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        key: const Key('credit_filter_indebted'),
                        showCheckmark: false,
                        avatar: Icon(
                          _indebtedOnly
                              ? Icons.check_circle_rounded
                              : Icons.filter_alt_outlined,
                          size: 16,
                          color: _indebtedOnly
                              ? PosColors.warning
                              : PosColors.textSecondary,
                        ),
                        label: Text(
                          s.filterIndebted,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _indebtedOnly
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: _indebtedOnly
                                ? PosColors.warning
                                : PosColors.textPrimary,
                          ),
                        ),
                        selected: _indebtedOnly,
                        selectedColor: PosColors.warning.withValues(alpha: 0.16),
                        backgroundColor: PosColors.cardOf(context),
                        side: BorderSide(
                          color: _indebtedOnly
                              ? PosColors.warning.withValues(alpha: 0.55)
                              : PosColors.borderOf(context),
                        ),
                        onSelected: (v) => setState(() => _indebtedOnly = v),
                      ),
                      ActionChip(
                        key: const Key('credit_sort_toggle'),
                        avatar: const Icon(
                          Icons.sort,
                          size: 15,
                          color: PosColors.primary,
                        ),
                        backgroundColor: PosColors.cardOf(context),
                        side: BorderSide(color: PosColors.borderOf(context)),
                        label: Text(
                          _sortByName
                              ? (english ? 'Sort: A–Z' : 'စီရန်: အမည်')
                              : (english ? 'Sort: Top Debt' : 'စီရန်: အကြွေးများ'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        onPressed: () =>
                            setState(() => _sortByName = !_sortByName),
                      ),
                    ],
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
                                onTap: () => _openCustomerDetail(c),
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
