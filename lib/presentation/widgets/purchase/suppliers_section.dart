part of '../purchase_management_view.dart';

enum SuppliersSectionMode { combined, suppliersOnly, accountsPayableOnly }

enum _SupplierViewMode { compact, detailed }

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
  _SupplierViewMode? _viewModeOverride;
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
      final byPay = b.payableBalance.compareTo(a.payableBalance);
      return byPay != 0 ? byPay : a.name.compareTo(b.name);
    });

    final filteredLedger = state.supplierLedger.where((e) {
      if (!_ledgerDateFilter.matches(e.createdAt)) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return e.supplierName.toLowerCase().contains(q) ||
          (e.poNumber?.toLowerCase().contains(q) ?? false) ||
          (e.note?.toLowerCase().contains(q) ?? false);
    }).toList();

    final aging = state.apAgingBuckets;
    final overdueTotal = state.overduePayableTotal;
    final overdueCount = state.overdueSupplierCount;

    final scrollableSummary = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PosKpiStrip(
            tiles: [
              PosKpiTile(
                icon: Icons.payments_outlined,
                label: english ? 'Total AP' : 'ပေးရန်ကျန် (AP)',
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
                label: english ? 'Suppliers' : 'Supplier',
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
        ],
      ),
    );

    return Column(
      children: [
        Container(
          color: PosColors.cardOf(context),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isApOnly
                          ? (english ? 'Accounts Payable' : 'ပေးရန်ကျန် (AP)')
                          : (english ? 'Suppliers' : 'ပစ္စည်းပေးသွင်းသူများ'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  if (_tabIndex == 0)
                    _SupplierViewModeToggle(
                      mode: viewMode,
                      onChanged: (m) => setState(() => _viewModeOverride = m),
                    ),
                  if (canManage && !_isApOnly) ...[
                    const SizedBox(width: 6),
                    IconButton.filled(
                      key: const Key('add_supplier_button'),
                      tooltip: english ? 'New Supplier' : 'Supplier အသစ်',
                      onPressed: () => _openSupplierForm(),
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(36, 36),
                        padding: EdgeInsets.zero,
                      ),
                      icon: const Icon(Icons.add_business_outlined, size: 19),
                    ),
                  ],
                ],
              ),
              if (!_isSuppliersOnly) ...[
                const SizedBox(height: 8),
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
                            : 'AP ငွေစာရင်း (${state.supplierLedger.length})',
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: tr(
                          'Supplier အမည်၊ ဖုန်း သို့မဟုတ် PO ရှာရန်...',
                        ),
                        prefixIcon: const Icon(Icons.search, size: 19),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_tabIndex == 0 && !_isApOnly) ...[
                    const SizedBox(width: 6),
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        english ? 'Due only' : 'ပေးရန်ကျန်သာ',
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _payableOnly,
                      onSelected: (v) => setState(() => _payableOnly = v),
                    ),
                  ],
                  if (_tabIndex == 0 && _isApOnly && overdueCount > 0) ...[
                    const SizedBox(width: 6),
                    FilterChip(
                      key: const Key('supplier_filter_overdue'),
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        english ? 'Overdue' : 'ရက်လွန်သာ',
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _overdueOnly,
                      onSelected: (v) => setState(() => _overdueOnly = v),
                    ),
                  ],
                ],
              ),
              if (_tabIndex == 1) ...[
                const SizedBox(height: 6),
                DateFilterBar(
                  keyPrefix: 'ap_ledger_date',
                  value: _ledgerDateFilter,
                  onChanged: (next) => setState(() => _ledgerDateFilter = next),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: PosColors.borderOf(context)),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(purchaseNotifierProvider.notifier).refreshPurchases(),
            child: _tabIndex == 0
                ? filteredSuppliers.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(12),
                          children: [
                            scrollableSummary,
                            const SizedBox(height: 40),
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
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 760;
                            if (wide) {
                              return ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(14),
                                itemCount: filteredSuppliers.length + 3,
                                itemBuilder: (context, index) {
                                  if (index == 0) return scrollableSummary;
                                  final listIndex = index - 1;
                                  if (listIndex == 0) {
                                    return _SupplierTableHeader(
                                      english: english,
                                    );
                                  }
                                  if (listIndex ==
                                      filteredSuppliers.length + 1) {
                                    return _SupplierTableFooter(
                                      count: filteredSuppliers.length,
                                      totalPayable: state.totalPayable,
                                      english: english,
                                    );
                                  }
                                  final s = filteredSuppliers[listIndex - 1];
                                  final unpaidPoCount = state
                                      .unpaidOrdersForSupplier(s.id)
                                      .length;
                                  final overdueDays = state
                                      .maxOverdueDaysForSupplier(s);
                                  return _SupplierTableRow(
                                    supplier: s,
                                    unpaidPoCount: unpaidPoCount,
                                    overdueDays: overdueDays,
                                    canManage: canManage,
                                    canPay: canPay,
                                    canDelete: canDelete,
                                    english: english,
                                    onTap: () => _openSupplierDetail(
                                      s,
                                      canManage: canManage,
                                      canPay: canPay,
                                    ),
                                    onPay: () => _openPaySupplier(s),
                                    onCreatePo: () =>
                                        _openCreatePoForSupplier(s),
                                    onEdit: () => _openSupplierForm(s),
                                    onDelete: () => _confirmDeleteSupplier(s),
                                  );
                                },
                              );
                            }
                            return ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(12),
                              itemCount: filteredSuppliers.length + 1,
                              separatorBuilder: (_, i) => SizedBox(
                                height: i == 0
                                    ? 0
                                    : viewMode == _SupplierViewMode.compact
                                    ? 6
                                    : 10,
                              ),
                              itemBuilder: (context, index) {
                                if (index == 0) return scrollableSummary;
                                final s = filteredSuppliers[index - 1];
                                final unpaidPoCount = state
                                    .unpaidOrdersForSupplier(s.id)
                                    .length;
                                final overdueDays = state
                                    .maxOverdueDaysForSupplier(s);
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
                                  onCopyPhone:
                                      s.phone != null &&
                                              s.phone!.trim().isNotEmpty
                                          ? () => _copyPhone(s.phone!.trim())
                                          : null,
                                  onDelete: () => _confirmDeleteSupplier(s),
                                );
                              },
                            );
                          },
                        )
                : filteredLedger.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    children: [
                      scrollableSummary,
                      const SizedBox(height: 40),
                      const _PurchaseEmptyState(
                        icon: Icons.receipt_long_outlined,
                        text: 'AP ငွေစာရင်းမှတ်တမ်း မရှိသေးပါ။',
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    itemCount: filteredLedger.length + 1,
                    separatorBuilder: (_, i) =>
                        SizedBox(height: i == 0 ? 0 : 10),
                    itemBuilder: (context, index) {
                      if (index == 0) return scrollableSummary;
                      return _LedgerEntryTile(entry: filteredLedger[index - 1]);
                    },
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
      color: PosColors.cardOf(context),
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
    final phone = (s.phone ?? '').trim();
    final address = (s.address ?? '').trim();
    final metaParts = <String>[
      if (phone.isNotEmpty) phone,
      if (address.isNotEmpty) address,
      if (s.paymentTermDays > 0) '${s.paymentTermDays}d',
      if (unpaidPoCount > 0) '$unpaidPoCount PO',
    ];

    return Material(
      color: PosColors.cardOf(context),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('supplier_card_${s.id}'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PosColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: hasPayable
                          ? PosColors.danger.withValues(alpha: 0.1)
                          : PosColors.primaryLight,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.storefront_outlined,
                      size: 18,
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
                                  fontWeight: FontWeight.w700,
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
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${overdueDays}d',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.danger,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (metaParts.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            metaParts.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PosColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatMmk(s.payableBalance),
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: balanceColor,
                        ),
                      ),
                      Text(
                        hasPayable ? 'AP' : 'Settled',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: balanceColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (hasActions) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (canDelete && onDelete != null)
                      IconButton(
                        key: Key('delete_supplier_${s.id}'),
                        tooltip: tr('ဖျက်မည်'),
                        visualDensity: VisualDensity.compact,
                        onPressed: onDelete,
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: PosColors.danger,
                        ),
                      ),
                    if (onCopyPhone != null)
                      IconButton(
                        tooltip: phone,
                        visualDensity: VisualDensity.compact,
                        onPressed: onCopyPhone,
                        icon: const Icon(
                          Icons.phone_outlined,
                          size: 18,
                          color: PosColors.textSecondary,
                        ),
                      ),
                    if (canManage) ...[
                      IconButton(
                        tooltip: tr('ပြင်မည်'),
                        visualDensity: VisualDensity.compact,
                        onPressed: onEdit,
                        icon: const Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      IconButton(
                        key: Key('create_po_for_${s.id}'),
                        tooltip: tr('PO အသစ်'),
                        visualDensity: VisualDensity.compact,
                        onPressed: onCreatePo,
                        icon: const Icon(
                          Icons.add_shopping_cart_outlined,
                          size: 18,
                          color: PosColors.primary,
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (canPay && hasPayable)
                      FilledButton.icon(
                        key: Key('pay_supplier_${s.id}'),
                        onPressed: onPay,
                        icon: const Icon(Icons.payments_outlined, size: 15),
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

class _SupplierTableHeader extends StatelessWidget {
  const _SupplierTableHeader({required this.english});

  final bool english;

  @override
  Widget build(BuildContext context) {
    const headerStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: PosColors.textSecondary,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: PosColors.surfaceMuted,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(english ? 'Name' : 'အမည်', style: headerStyle),
          ),
          SizedBox(
            width: 120,
            child: Text(english ? 'Phone' : 'ဖုန်း', style: headerStyle),
          ),
          SizedBox(
            width: 96,
            child: Text(english ? 'Status' : 'အခြေအနေ', style: headerStyle),
          ),
          SizedBox(
            width: 112,
            child: Text(english ? 'AP Due' : 'ပေးရန်ကျန်', style: headerStyle),
          ),
          SizedBox(
            width: 124,
            child: Text(
              english ? 'Actions' : 'လုပ်ဆောင်ချက်',
              style: headerStyle,
            ),
          ),
          const SizedBox(width: 114),
        ],
      ),
    );
  }
}

class _SupplierTableRow extends StatelessWidget {
  const _SupplierTableRow({
    required this.supplier,
    required this.unpaidPoCount,
    required this.overdueDays,
    required this.canManage,
    required this.canPay,
    required this.canDelete,
    required this.english,
    required this.onTap,
    required this.onPay,
    required this.onCreatePo,
    required this.onEdit,
    required this.onDelete,
  });

  final Supplier supplier;
  final int unpaidPoCount;
  final int overdueDays;
  final bool canManage;
  final bool canPay;
  final bool canDelete;
  final bool english;
  final VoidCallback onTap;
  final VoidCallback onPay;
  final VoidCallback onCreatePo;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = supplier;
    final hasPayable = s.hasPayable;
    final phone = (s.phone ?? '').trim();
    final initial = s.name.trim().isEmpty
        ? '?'
        : s.name.trim().substring(0, 1).toUpperCase();
    final statusColor = overdueDays > 0 || hasPayable
        ? PosColors.danger
        : PosColors.success;
    final statusLabel = overdueDays > 0
        ? (english ? 'Overdue ${overdueDays}d' : 'ရက်လွန် $overdueDays ရက်')
        : hasPayable
        ? (english ? '$unpaidPoCount unpaid' : '$unpaidPoCount ခုကျန်')
        : (english ? 'Settled' : 'ရှင်းပြီး');

    return Material(
      color: PosColors.cardOf(context),
      child: InkWell(
        key: Key('supplier_card_${s.id}'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: PosColors.border),
              right: BorderSide(color: PosColors.border),
              bottom: BorderSide(color: PosColors.border),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: hasPayable
                            ? PosColors.danger.withValues(alpha: 0.1)
                            : PosColors.primaryLight,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: hasPayable
                              ? PosColors.danger
                              : PosColors.primaryDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        s.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 120,
                child: Text(
                  phone.isNotEmpty ? phone : '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Text(
                  statusLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
              SizedBox(
                width: 112,
                child: Text(
                  formatMmk(s.payableBalance),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: hasPayable
                        ? PosColors.danger
                        : PosColors.textPrimary,
                  ),
                ),
              ),
              SizedBox(
                width: 124,
                child: Row(
                  children: [
                    if (canPay && hasPayable) ...[
                      _CircleTableAction(
                        key: Key('pay_supplier_${s.id}'),
                        icon: Icons.payments_outlined,
                        color: PosColors.danger,
                        tooltip: english ? 'Pay AP' : 'ငွေချေမည်',
                        onTap: onPay,
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (canManage) ...[
                      _CircleTableAction(
                        icon: Icons.add_shopping_cart_outlined,
                        color: PosColors.primary,
                        tooltip: english ? 'New PO' : 'PO အသစ်',
                        onTap: onCreatePo,
                      ),
                      const SizedBox(width: 6),
                      _CircleTableAction(
                        icon: Icons.edit_outlined,
                        color: PosColors.textSecondary,
                        tooltip: english ? 'Edit' : 'ပြင်ဆင်',
                        onTap: onEdit,
                      ),
                    ],
                    if (canDelete) ...[
                      const SizedBox(width: 6),
                      _CircleTableAction(
                        key: Key('delete_supplier_${s.id}'),
                        icon: Icons.close_rounded,
                        color: PosColors.danger,
                        tooltip: english ? 'Delete' : 'ဖျက်မည်',
                        onTap: onDelete,
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                width: 114,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: onTap,
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primaryDark,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      english ? 'VIEW DETAILS' : 'အသေးစိတ်',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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

class _CircleTableAction extends StatelessWidget {
  const _CircleTableAction({
    super.key,
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: PosColors.border),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
      ),
    );
  }
}

class _SupplierTableFooter extends StatelessWidget {
  const _SupplierTableFooter({
    required this.count,
    required this.totalPayable,
    required this.english,
  });

  final int count;
  final int totalPayable;
  final bool english;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
        border: Border(
          left: BorderSide(color: PosColors.border),
          right: BorderSide(color: PosColors.border),
          bottom: BorderSide(color: PosColors.border),
        ),
      ),
      child: Row(
        children: [
          Text(
            english ? '$count suppliers' : 'Supplier $count ဦး',
            style: const TextStyle(
              fontSize: 12,
              color: PosColors.textSecondary,
            ),
          ),
          const Spacer(),
          Text(
            english
                ? 'Total AP: ${formatMmk(totalPayable)}'
                : 'စုစုပေါင်း AP: ${formatMmk(totalPayable)}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: totalPayable > 0
                  ? PosColors.danger
                  : PosColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
