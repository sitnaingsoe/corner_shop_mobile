part of '../purchase_management_view.dart';

enum SuppliersSectionMode { combined, suppliersOnly, accountsPayableOnly }

enum _SupplierSort { payableDesc, nameAsc, newestFirst }

enum _SupplierViewMode { compact, detailed }

enum _LedgerTypeFilter { all, receivesOnly, paymentsOnly }

class SuppliersSection extends ConsumerStatefulWidget {
  const SuppliersSection({
    super.key,
    this.mode = SuppliersSectionMode.combined,
  });

  final SuppliersSectionMode mode;

  @override
  ConsumerState<SuppliersSection> createState() => _SuppliersSectionState();
}

class _SuppliersSectionState extends ConsumerState<SuppliersSection> {
  late int _tabIndex;
  String _search = '';
  bool _payableOnly = false;
  bool _overdueOnly = false;
  _SupplierSort _sort = _SupplierSort.payableDesc;
  _SupplierViewMode? _viewModeOverride;
  _LedgerTypeFilter _ledgerTypeFilter = _LedgerTypeFilter.all;
  String? _ledgerSupplierId;
  DateFilterSelection _ledgerDateFilter = const DateFilterSelection.all();

  bool get _isApOnly =>
      widget.mode == SuppliersSectionMode.accountsPayableOnly;
  bool get _isSuppliersOnly =>
      widget.mode == SuppliersSectionMode.suppliersOnly;

  @override
  void initState() {
    super.initState();
    // In AP mode, tab 0 = Payables Due (with direct Pay action), tab 1 = AP Ledger.
    _tabIndex = 0;
  }

  @override
  void didUpdateWidget(covariant SuppliersSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode != oldWidget.mode) {
      _tabIndex = 0;
      _overdueOnly = false;
      _payableOnly = false;
    }
  }

  void _showToast(String msg, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? PosColors.danger : PosColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _copyPhone(String phone) {
    Clipboard.setData(ClipboardData(text: phone));
    _showToast('ဖုန်းနံပါတ် ($phone) Copy ကူးပြီးပါပြီ');
  }

  Future<void> _openSupplierForm([Supplier? existing]) async {
    final saved = await showDialog<Supplier>(
      context: context,
      builder: (_) => SupplierFormDialog(existing: existing),
    );
    if (!mounted || saved == null) return;
    _showToast('Supplier "${saved.name}" သိမ်းဆည်းပြီးပါပြီ');
  }

  Future<void> _openPaySupplier(
    Supplier supplier, {
    PurchaseOrder? order,
  }) async {
    final entry = await showDialog<SupplierLedgerEntry>(
      context: context,
      builder: (_) => RecordSupplierPaymentDialog(
        supplier: supplier,
        initialOrder: order,
      ),
    );
    if (!mounted || entry == null) return;
    _showToast(
      '${supplier.name} သို့ ${formatMmk(entry.amount)} ပေးချေပြီး (ကျန် ${formatMmk(entry.balanceAfter)})',
    );
  }

  Future<void> _openCreatePoForSupplier(Supplier supplier) async {
    final created = await showDialog<PurchaseOrder>(
      context: context,
      builder: (_) =>
          CreatePurchaseOrderDialog(initialSupplierId: supplier.id),
    );
    if (!mounted || created == null) return;
    _showToast('${created.poNumber} (${supplier.name}) ဖွင့်ပြီးပါပြီ');
  }

  Future<void> _openSupplierDetail(
    Supplier supplier, {
    required bool canManage,
    required bool canPay,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => SupplierDetailDialog(
        supplierId: supplier.id,
        canManage: canManage,
        canPay: canPay,
        onEdit: (s) => _openSupplierForm(s),
        onPay: (s, {order}) => _openPaySupplier(s, order: order),
        onCreatePo: (s) => _openCreatePoForSupplier(s),
      ),
    );
  }

  Future<void> _confirmDeleteSupplier(Supplier supplier) async {
    final hasPayable = supplier.payableBalance > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('confirm_delete_supplier_dialog'),
        title: const Text('Supplier ဖျက်မလား?'),
        content: Text(
          hasPayable
              ? '"${supplier.name}" တွင် ပေးရန်ကျန်ငွေ (${formatMmk(supplier.payableBalance)}) ရှိနေသဖြင့် ဖျက်၍ မရပါ။ ငွေအရင် ရှင်းလင်းပေးပါ။'
              : '"${supplier.name}" ကို စာရင်းမှ ဖျက်မည်လား? ယခင် အဝယ်အော်ဒါ (PO) နှင့် AP မှတ်တမ်းများ မပျက်ပါ။',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          if (!hasPayable)
            FilledButton(
              key: const Key('confirm_delete_supplier_button'),
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
              child: const Text('ဖျက်မည်'),
            ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final err = await ref
        .read(purchaseNotifierProvider.notifier)
        .deleteSupplier(supplier.id);
    if (!mounted) return;
    _showToast(
      err ?? '"${supplier.name}" ကို ဖျက်ပြီးပါပြီ',
      isError: err != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(purchaseNotifierProvider);
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final role = ref.watch(authNotifierProvider.select((s) => s.session?.role));
    final canManage = role?.canManageSuppliersAndPurchases ?? false;
    final canPay = role?.canRecordSupplierPayment ?? false;
    final canDelete = role?.canDeleteSupplier ?? false;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final viewMode =
        _viewModeOverride ??
        (screenWidth < 700
            ? _SupplierViewMode.compact
            : _SupplierViewMode.detailed);

    final filteredSuppliers = state.suppliers.where((s) {
      if ((_isApOnly || _payableOnly) && s.payableBalance <= 0) return false;
      if (_overdueOnly && state.maxOverdueDaysForSupplier(s) <= 0) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          (s.phone?.toLowerCase().contains(q) ?? false) ||
          (s.address?.toLowerCase().contains(q) ?? false);
    }).toList();

    filteredSuppliers.sort((a, b) {
      switch (_sort) {
        case _SupplierSort.payableDesc:
          final byPay = b.payableBalance.compareTo(a.payableBalance);
          return byPay != 0 ? byPay : a.name.compareTo(b.name);
        case _SupplierSort.nameAsc:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _SupplierSort.newestFirst:
          return b.createdAt.compareTo(a.createdAt);
      }
    });

    final filteredLedger = state.supplierLedger.where((e) {
      if (!_ledgerDateFilter.matches(e.createdAt)) return false;
      if (_ledgerSupplierId != null && e.supplierId != _ledgerSupplierId) {
        return false;
      }
      if (_ledgerTypeFilter == _LedgerTypeFilter.receivesOnly &&
          !e.increasesPayable) {
        return false;
      }
      if (_ledgerTypeFilter == _LedgerTypeFilter.paymentsOnly &&
          e.increasesPayable) {
        return false;
      }
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return e.supplierName.toLowerCase().contains(q) ||
          (e.poNumber?.toLowerCase().contains(q) ?? false) ||
          (e.note?.toLowerCase().contains(q) ?? false);
    }).toList();

    final ledgerReceivedTotal = filteredLedger
        .where((e) => e.increasesPayable)
        .fold<int>(0, (sum, e) => sum + e.amount);
    final ledgerPaidTotal = filteredLedger
        .where((e) => !e.increasesPayable)
        .fold<int>(0, (sum, e) => sum + e.amount);

    final aging = state.apAgingBuckets;
    final overdueTotal = state.overduePayableTotal;
    final overdueCount = state.overdueSupplierCount;

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PosPageHeader(
                icon: _isApOnly
                    ? Icons.request_quote_outlined
                    : Icons.local_shipping_outlined,
                accentColor: _isApOnly && state.totalPayable > 0
                    ? PosColors.danger
                    : PosColors.primary,
                title: _isApOnly
                    ? 'ပေးရန်ကျန် (AP)'
                    : 'ပစ္စည်းပေးသွင်းသူများ',
                subtitle: _isApOnly
                    ? (english
                          ? 'Track supplier balances, aging & record payments'
                          : 'Supplier ပေးရန်ကျန်စာရင်း၊ ရက်လွန်စာရင်းနှင့် ငွေပေးချေမှုများ')
                    : (english
                          ? 'Manage suppliers, credit terms & payable balances'
                          : 'Supplier များ၊ ငွေချေရက်နှင့် ပေးရန်ကျန်စာရင်း စီမံခန့်ခွဲရန်'),
                trailing: canManage && !_isApOnly
                    ? FilledButton.icon(
                        key: const Key('add_supplier_button'),
                        onPressed: () => _openSupplierForm(),
                        icon: const Icon(Icons.add_business_outlined, size: 17),
                        label: const Text('Supplier အသစ်'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 10),
              PosKpiStrip(
                tiles: [
                  PosKpiTile(
                    icon: Icons.payments_outlined,
                    label: english
                        ? 'Total AP Payable'
                        : 'စုစုပေါင်း ပေးရန်ကျန် (AP)',
                    value: formatMmk(state.totalPayable),
                    accentColor: state.totalPayable > 0
                        ? PosColors.danger
                        : PosColors.success,
                  ),
                  if (_isApOnly || overdueTotal > 0)
                    PosKpiTile(
                      icon: Icons.event_busy_outlined,
                      label: english
                          ? 'Overdue ($overdueCount)'
                          : 'ရက်လွန် ($overdueCount ဦး)',
                      value: formatMmk(overdueTotal),
                      accentColor: overdueTotal > 0
                          ? PosColors.danger
                          : PosColors.success,
                    ),
                  PosKpiTile(
                    icon: Icons.warning_amber_rounded,
                    label: english ? 'With Payable' : 'ပေးရန်ကျန်ရှိသူ',
                    value: '${state.indebtedSupplierCount}',
                    accentColor: state.indebtedSupplierCount > 0
                        ? PosColors.warning
                        : PosColors.success,
                  ),
                  PosKpiTile(
                    icon: Icons.storefront_outlined,
                    label: english ? 'Suppliers' : 'Supplier စုစုပေါင်း',
                    value: '${state.suppliers.length}',
                  ),
                ],
              ),
              if (_isApOnly && state.totalPayable > 0) ...[
                const SizedBox(height: 8),
                _ApAgingBar(
                  days0To7: aging.days0To7,
                  days8To30: aging.days8To30,
                  days31Plus: aging.days31Plus,
                  english: english,
                ),
              ],
              if (!_isSuppliersOnly) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: PosPillTabBar(
                    tabs: [
                      PosPillTab(
                        key: const Key('suppliers_tab_list'),
                        icon: _isApOnly
                            ? Icons.account_balance_wallet_outlined
                            : Icons.local_shipping_outlined,
                        label: _isApOnly
                            ? (english
                                  ? 'Payables Due (${state.indebtedSupplierCount})'
                                  : 'ပေးရန်ကျန်ရှိသူ (${state.indebtedSupplierCount})')
                            : (english
                                  ? 'Suppliers (${state.suppliers.length})'
                                  : 'Supplier စာရင်း (${state.suppliers.length})'),
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                      PosPillTab(
                        key: const Key('suppliers_tab_ledger'),
                        icon: Icons.receipt_long_outlined,
                        label: english
                            ? 'AP Ledger (${state.supplierLedger.length})'
                            : 'AP ငွေစာရင်းမှတ်တမ်း (${state.supplierLedger.length})',
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: tr('Supplier အမည်၊ ဖုန်း သို့မဟုတ် PO ရှာရန်...'),
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_tabIndex == 0) ...[
                    if (!_isApOnly)
                      FilterChip(
                        avatar: const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 16,
                        ),
                        label: const Text('ပေးရန်ကျန်သာ'),
                        selected: _payableOnly,
                        onSelected: (v) => setState(() => _payableOnly = v),
                      ),
                    if (overdueCount > 0 || _isApOnly)
                      FilterChip(
                        key: const Key('supplier_filter_overdue'),
                        avatar: const Icon(
                          Icons.event_busy_outlined,
                          size: 16,
                        ),
                        label: Text(english ? 'Overdue' : 'ရက်လွန်သာ'),
                        selected: _overdueOnly,
                        onSelected: (v) => setState(() => _overdueOnly = v),
                      ),
                    PopupMenuButton<_SupplierSort>(
                      key: const Key('supplier_sort_button'),
                      tooltip: english ? 'Sort' : 'စီရန်',
                      onSelected: (s) => setState(() => _sort = s),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _SupplierSort.payableDesc,
                          child: Text(
                            english ? 'Highest Payable' : 'ပေးရန်ကျန် အများဆုံး',
                          ),
                        ),
                        PopupMenuItem(
                          value: _SupplierSort.nameAsc,
                          child: Text(english ? 'Name (A–Z)' : 'အမည် (A–Z)'),
                        ),
                        PopupMenuItem(
                          value: _SupplierSort.newestFirst,
                          child: Text(english ? 'Newest First' : 'အသစ်ဆုံး'),
                        ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.sort, size: 16),
                            const SizedBox(width: 5),
                            Text(
                              switch (_sort) {
                                _SupplierSort.payableDesc =>
                                  english ? 'Payable' : 'ပေးရန်ကျန်',
                                _SupplierSort.nameAsc =>
                                  english ? 'A–Z' : 'အမည်',
                                _SupplierSort.newestFirst =>
                                  english ? 'Newest' : 'အသစ်ဆုံး',
                              },
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _SupplierViewModeToggle(
                      mode: viewMode,
                      onChanged: (m) => setState(() => _viewModeOverride = m),
                    ),
                  ],
                  if (_tabIndex == 1) ...[
                    ChoiceChip(
                      label: Text(english ? 'All' : 'အားလုံး'),
                      selected: _ledgerTypeFilter == _LedgerTypeFilter.all,
                      onSelected: (_) => setState(
                        () => _ledgerTypeFilter = _LedgerTypeFilter.all,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(english ? 'Receives' : 'ကုန်အဝင်'),
                      selected:
                          _ledgerTypeFilter == _LedgerTypeFilter.receivesOnly,
                      onSelected: (_) => setState(
                        () =>
                            _ledgerTypeFilter = _LedgerTypeFilter.receivesOnly,
                      ),
                    ),
                    ChoiceChip(
                      label: Text(english ? 'Payments' : 'ငွေပေးချေ'),
                      selected:
                          _ledgerTypeFilter == _LedgerTypeFilter.paymentsOnly,
                      onSelected: (_) => setState(
                        () =>
                            _ledgerTypeFilter = _LedgerTypeFilter.paymentsOnly,
                      ),
                    ),
                    if (state.suppliers.isNotEmpty)
                      SizedBox(
                        width: 210,
                        child: DropdownButtonFormField<String?>(
                          key: const Key('ap_ledger_supplier_filter'),
                          initialValue:
                              state.suppliers.any(
                                (s) => s.id == _ledgerSupplierId,
                              )
                              ? _ledgerSupplierId
                              : null,
                          isExpanded: true,
                          isDense: true,
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          items: [
                            DropdownMenuItem<String?>(
                              value: null,
                              child: Text(
                                english ? 'All Suppliers' : 'Supplier အားလုံး',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final s in state.suppliers)
                              DropdownMenuItem<String?>(
                                value: s.id,
                                child: Text(
                                  s.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _ledgerSupplierId = v),
                        ),
                      ),
                  ],
                ],
              ),
              if (_tabIndex == 1) ...[
                const SizedBox(height: 8),
                DateFilterBar(
                  keyPrefix: 'ap_ledger_date',
                  value: _ledgerDateFilter,
                  onChanged: (next) => setState(() => _ledgerDateFilter = next),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _PoSummaryChip(
                      label: english ? 'Period Purchases' : 'ကုန်အဝင်ပေါင်း',
                      value: '+${formatMmk(ledgerReceivedTotal)}',
                      valueColor: PosColors.danger,
                      backgroundColor: PosColors.danger.withValues(alpha: 0.08),
                    ),
                    _PoSummaryChip(
                      label: english ? 'Period Payments' : 'ငွေပေးချေပေါင်း',
                      value: '-${formatMmk(ledgerPaidTotal)}',
                      valueColor: PosColors.success,
                      backgroundColor: PosColors.success.withValues(
                        alpha: 0.08,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(purchaseNotifierProvider.notifier).refreshPurchases(),
            child: _tabIndex == 0
                ? filteredSuppliers.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 60),
                            _PurchaseEmptyState(
                              icon: _isApOnly
                                  ? Icons.check_circle_outline
                                  : Icons.local_shipping_outlined,
                              text: _isApOnly
                                  ? 'ပေးရန်ကျန်ရှိသော Supplier မရှိပါ။'
                                  : 'Supplier စာရင်း မရှိသေးပါ။',
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(14),
                          itemCount: filteredSuppliers.length,
                          separatorBuilder: (_, _) =>
                              SizedBox(height: viewMode == _SupplierViewMode.compact ? 6 : 10),
                          itemBuilder: (context, index) {
                            final s = filteredSuppliers[index];
                            final unpaidPoCount = state
                                .unpaidOrdersForSupplier(s.id)
                                .length;
                            final overdueDays = state.maxOverdueDaysForSupplier(
                              s,
                            );
                            if (viewMode == _SupplierViewMode.compact) {
                              return _CompactSupplierRow(
                                supplier: s,
                                unpaidPoCount: unpaidPoCount,
                                overdueDays: overdueDays,
                                canPay: canPay,
                                onTap: () => _openSupplierDetail(
                                  s,
                                  canManage: canManage,
                                  canPay: canPay,
                                ),
                                onPay: () => _openPaySupplier(s),
                              );
                            }
                            return _SupplierCard(
                              supplier: s,
                              unpaidPoCount: unpaidPoCount,
                              overdueDays: overdueDays,
                              canManage: canManage,
                              canPay: canPay,
                              canDelete: canDelete,
                              onTap: () => _openSupplierDetail(
                                s,
                                canManage: canManage,
                                canPay: canPay,
                              ),
                              onEdit: () => _openSupplierForm(s),
                              onPay: () => _openPaySupplier(s),
                              onCreatePo: () => _openCreatePoForSupplier(s),
                              onCopyPhone: s.phone != null &&
                                      s.phone!.trim().isNotEmpty
                                  ? () => _copyPhone(s.phone!.trim())
                                  : null,
                              onDelete: () => _confirmDeleteSupplier(s),
                            );
                          },
                        )
                : filteredLedger.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 60),
                      _PurchaseEmptyState(
                        icon: Icons.receipt_long_outlined,
                        text: 'AP ငွေစာရင်းမှတ်တမ်း မရှိသေးပါ။',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(14),
                    itemCount: filteredLedger.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) =>
                        _LedgerEntryTile(entry: filteredLedger[index]),
                  ),
          ),
        ),
      ],
    );
  }
}

class _ApAgingBar extends StatelessWidget {
  const _ApAgingBar({
    required this.days0To7,
    required this.days8To30,
    required this.days31Plus,
    required this.english,
  });

  final int days0To7;
  final int days8To30;
  final int days31Plus;
  final bool english;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('ap_aging_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: PosColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.schedule_outlined,
                size: 14,
                color: PosColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                english ? 'AP Aging:' : 'ကြာချိန်အလိုက် AP:',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: PosColors.textSecondary,
                ),
              ),
            ],
          ),
          _AgingPill(
            label: english ? '0–7d' : '0–7 ရက်',
            amount: days0To7,
            color: PosColors.primaryDark,
          ),
          _AgingPill(
            label: english ? '8–30d' : '8–30 ရက်',
            amount: days8To30,
            color: PosColors.warning,
          ),
          _AgingPill(
            label: english ? '30+d' : '30+ ရက်',
            amount: days31Plus,
            color: PosColors.danger,
          ),
        ],
      ),
    );
  }
}

class _AgingPill extends StatelessWidget {
  const _AgingPill({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '$label: ${formatMmk(amount)}',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _SupplierViewModeToggle extends StatelessWidget {
  const _SupplierViewModeToggle({
    required this.mode,
    required this.onChanged,
  });

  final _SupplierViewMode mode;
  final ValueChanged<_SupplierViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: PosColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: const Key('supplier_view_compact'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => onChanged(_SupplierViewMode.compact),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: mode == _SupplierViewMode.compact
                    ? Colors.white
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.view_list_outlined,
                size: 16,
                color: mode == _SupplierViewMode.compact
                    ? PosColors.primaryDark
                    : PosColors.textSecondary,
              ),
            ),
          ),
          InkWell(
            key: const Key('supplier_view_detailed'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => onChanged(_SupplierViewMode.detailed),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: mode == _SupplierViewMode.detailed
                    ? Colors.white
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.view_agenda_outlined,
                size: 16,
                color: mode == _SupplierViewMode.detailed
                    ? PosColors.primaryDark
                    : PosColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactSupplierRow extends StatelessWidget {
  const _CompactSupplierRow({
    required this.supplier,
    required this.unpaidPoCount,
    required this.overdueDays,
    required this.canPay,
    required this.onTap,
    required this.onPay,
  });

  final Supplier supplier;
  final int unpaidPoCount;
  final int overdueDays;
  final bool canPay;
  final VoidCallback onTap;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final s = supplier;
    final hasPayable = s.hasPayable;
    final balanceColor = hasPayable ? PosColors.danger : PosColors.success;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: Key('compact_supplier_row_${s.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: overdueDays > 0
                  ? PosColors.danger.withValues(alpha: 0.45)
                  : PosColors.border,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: PosColors.textPrimary,
                            ),
                          ),
                        ),
                        if (overdueDays > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: PosColors.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'ရက်လွန် $overdueDays ရက်',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: PosColors.danger,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (s.phone != null && s.phone!.trim().isNotEmpty)
                          s.phone!.trim(),
                        if (unpaidPoCount > 0) 'PO ကျန် $unpaidPoCount ခု',
                        if (s.paymentTermDays > 0) '${s.paymentTermDays} ရက်',
                      ].join(' · '),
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
              const SizedBox(width: 8),
              Text(
                formatMmk(s.payableBalance),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: balanceColor,
                ),
              ),
              if (canPay && hasPayable) ...[
                const SizedBox(width: 8),
                FilledButton(
                  key: Key('pay_supplier_${s.id}'),
                  onPressed: onPay,
                  style: _compactDangerActionStyle,
                  child: const Text('ချေမည်'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SupplierCard extends StatelessWidget {
  const _SupplierCard({
    required this.supplier,
    required this.unpaidPoCount,
    required this.overdueDays,
    required this.canManage,
    required this.canPay,
    required this.onTap,
    required this.onEdit,
    required this.onPay,
    required this.onCreatePo,
    this.onCopyPhone,
    this.canDelete = false,
    this.onDelete,
  });

  final Supplier supplier;
  final int unpaidPoCount;
  final int overdueDays;
  final bool canManage;
  final bool canPay;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onPay;
  final VoidCallback onCreatePo;
  final VoidCallback? onCopyPhone;
  final bool canDelete;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = supplier;
    final hasPayable = s.hasPayable;
    final balanceColor = hasPayable ? PosColors.danger : PosColors.success;
    final hasActions = canManage || canDelete || (canPay && hasPayable);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('supplier_card_${s.id}'),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: overdueDays > 0
                  ? PosColors.danger.withValues(alpha: 0.55)
                  : hasPayable
                  ? PosColors.danger.withValues(alpha: 0.35)
                  : PosColors.border,
            ),
            boxShadow: PosShadows.subtle,
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 3.5, color: balanceColor),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: hasPayable
                                    ? PosColors.danger.withValues(alpha: 0.1)
                                    : PosColors.primaryLight,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.storefront_outlined,
                                size: 19,
                                color: hasPayable
                                    ? PosColors.danger
                                    : PosColors.primaryDark,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          s.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                            color: PosColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                      if (overdueDays > 0) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: PosColors.danger.withValues(
                                              alpha: 0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            'ရက်လွန် $overdueDays ရက်',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: PosColors.danger,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (s.phone != null &&
                                      s.phone!.trim().isNotEmpty) ...[
                                    const SizedBox(height: 1),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            s.phone!.trim(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: PosColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                        if (onCopyPhone != null) ...[
                                          const SizedBox(width: 4),
                                          InkWell(
                                            onTap: onCopyPhone,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            child: const Padding(
                                              padding: EdgeInsets.all(2),
                                              child: Icon(
                                                Icons.copy_outlined,
                                                size: 13,
                                                color: PosColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: balanceColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'ပေးရန်ကျန် (AP): ${formatMmk(s.payableBalance)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: balanceColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (s.address != null &&
                                s.address!.trim().isNotEmpty)
                              _InfoPill(
                                icon: Icons.location_on_outlined,
                                text: s.address!,
                              ),
                            if (s.paymentTermDays > 0)
                              _InfoPill(
                                icon: Icons.schedule_outlined,
                                text: 'ငွေချေရက်: ${s.paymentTermDays} ရက်',
                              ),
                            if (unpaidPoCount > 0)
                              _InfoPill(
                                icon: Icons.receipt_long_outlined,
                                text: 'ပေးရန်ကျန် PO: $unpaidPoCount ခု',
                              ),
                          ],
                        ),
                        if (hasActions) ...[
                          const SizedBox(height: 10),
                          const Divider(height: 1, color: PosColors.border),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.end,
                            children: [
                              if (canDelete && onDelete != null)
                                IconButton(
                                  key: Key('delete_supplier_${s.id}'),
                                  tooltip: tr('ဖျက်မည်'),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: onDelete,
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 19,
                                    color: PosColors.danger,
                                  ),
                                ),
                              if (canManage)
                                OutlinedButton.icon(
                                  key: Key('create_po_for_${s.id}'),
                                  onPressed: onCreatePo,
                                  icon: const Icon(
                                    Icons.add_shopping_cart_outlined,
                                    size: 15,
                                  ),
                                  label: const Text('PO အသစ်'),
                                  style: _compactOutlinedActionStyle,
                                ),
                              if (canManage)
                                OutlinedButton.icon(
                                  onPressed: onEdit,
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('ပြင်မည်'),
                                  style: _compactOutlinedActionStyle,
                                ),
                              if (canPay && hasPayable)
                                FilledButton.icon(
                                  key: Key('pay_supplier_${s.id}'),
                                  onPressed: onPay,
                                  icon: const Icon(
                                    Icons.payments_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('ငွေချေမည်'),
                                  style: _compactDangerActionStyle,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LedgerEntryTile extends StatelessWidget {
  const _LedgerEntryTile({required this.entry});

  final SupplierLedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final isIncrease = e.increasesPayable;
    final color = isIncrease ? PosColors.danger : PosColors.success;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  e.type.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  formatDateTime(e.createdAt),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            e.supplierName,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: PosColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${e.poNumber ?? e.paymentMethod?.label ?? ''} • ${e.actorName}'
            '${e.note != null ? ' • ${e.note}' : ''}',
            style: const TextStyle(
              fontSize: 11.5,
              color: PosColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'ကျန် ${formatMmk(e.balanceAfter)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              Text(
                '${isIncrease ? '+' : '-'}${formatMmk(e.amount)}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
