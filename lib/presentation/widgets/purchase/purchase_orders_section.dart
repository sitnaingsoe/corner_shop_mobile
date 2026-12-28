part of '../purchase_management_view.dart';

class PurchaseOrdersSection extends ConsumerStatefulWidget {
  const PurchaseOrdersSection({super.key});

  @override
  ConsumerState<PurchaseOrdersSection> createState() =>
      _PurchaseOrdersSectionState();
}

class _PurchaseOrdersSectionState extends ConsumerState<PurchaseOrdersSection> {
  _PoFilter _filter = _PoFilter.all;
  _PoViewMode _viewMode = _PoViewMode.compact;
  final Set<String> _expandedPoIds = <String>{};
  DateFilterSelection _dateFilter = const DateFilterSelection.all();
  String _search = '';

  void _toggleExpanded(String poId) {
    setState(() {
      if (!_expandedPoIds.add(poId)) {
        _expandedPoIds.remove(poId);
      }
    });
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

  Future<void> _openCreatePoDialog() async {
    final created = await showDialog<PurchaseOrder>(
      context: context,
      builder: (_) => const CreatePurchaseOrderDialog(),
    );
    if (!mounted || created == null) return;
    _showToast(
      created.status == PurchaseOrderStatus.received
          ? '${created.poNumber} ဖွင့်ပြီး Stock & ပျမ်းမျှအရင်း Update လုပ်ပြီးပါပြီ'
          : '${created.poNumber} အဝယ်အော်ဒါ ဖွင့်ပြီးပါပြီ',
    );
  }

  Future<void> _openReceiveDialog(PurchaseOrder order) async {
    final res =
        await showDialog<
          ({PurchaseOrder order, List<CostUpdateSummary> costUpdates})
        >(
          context: context,
          builder: (_) => ReceivePurchaseOrderDialog(order: order),
        );
    if (!mounted || res == null) return;
    final cogsText = res.costUpdates
        .map((c) => '${c.productName}: ${formatMmk(c.newWeightedCostPrice)}')
        .take(2)
        .join(', ');
    _showToast(
      '${res.order.poNumber} ကုန်အဝင်လက်ခံပြီး • COGS Update: $cogsText',
    );
  }

  Future<void> _openPayApDialog(PurchaseOrder order) async {
    final suppliers = ref.read(purchaseNotifierProvider).suppliers;
    final supplier = suppliers.cast<Supplier?>().firstWhere(
      (s) => s?.id == order.supplierId,
      orElse: () => null,
    );
    if (supplier == null) return;
    final entry = await showDialog<SupplierLedgerEntry>(
      context: context,
      builder: (_) =>
          RecordSupplierPaymentDialog(supplier: supplier, initialOrder: order),
    );
    if (!mounted || entry == null) return;
    _showToast(
      '${supplier.name} သို့ ${formatMmk(entry.amount)} ပေးချေပြီးပါပြီ',
    );
  }

  Future<void> _openPrintLabelsForPo(PurchaseOrder order) async {
    final products = ref.read(catalogNotifierProvider).products;
    final byId = {for (final p in products) p.id: p};
    final batch = <BarcodeLabelItem>[];
    for (final item in order.items) {
      final p = byId[item.productId];
      if (p == null) continue;
      final qtyBase =
          (item.receivedQty > 0 ? item.receivedQty : item.orderedQty) *
          item.conversionToBase;
      final copies = qtyBase.round().clamp(1, 100);
      final barcode =
          p.barcodes.isNotEmpty && p.barcodes.first.trim().isNotEmpty
          ? p.barcodes.first.trim()
          : p.sku;
      batch.add(
        BarcodeLabelItem(
          productId: p.id,
          productName: p.name,
          sku: p.sku,
          barcodeValue: barcode,
          unitName: p.defaultUnit.unitName,
          retailPrice: p.defaultUnit.retailPrice,
          wholesalePrice: p.defaultUnit.wholesalePrice,
          copies: copies,
        ),
      );
    }
    if (batch.isEmpty) return;
    await showBarcodeLabelPrintDialog(context, initialBatch: batch);
  }

  Future<void> _cancelPo(PurchaseOrder order) async {
    final err = await ref
        .read(purchaseNotifierProvider.notifier)
        .cancelPurchaseOrder(purchaseOrderId: order.id);
    if (!mounted) return;
    if (err != null) {
      _showToast(err, isError: true);
    } else {
      _showToast('${order.poNumber} ကို ပယ်ဖျက်ပြီးပါပြီ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final purchaseState = ref.watch(purchaseNotifierProvider);
    final role = ref.watch(authNotifierProvider.select((s) => s.session?.role));
    final canManage = role?.canManageSuppliersAndPurchases ?? false;
    final canPay = role?.canRecordSupplierPayment ?? false;

    final orders = purchaseState.purchaseOrders.where((po) {
      if (!_dateFilter.matches(po.createdAt)) return false;
      if (_filter == _PoFilter.open && !po.canReceive) return false;
      if (_filter == _PoFilter.received &&
          po.status != PurchaseOrderStatus.received) {
        return false;
      }
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return po.poNumber.toLowerCase().contains(q) ||
          po.supplierName.toLowerCase().contains(q) ||
          po.items.any((i) => i.productName.toLowerCase().contains(q));
    }).toList();

    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PosPageHeader(
                icon: Icons.shopping_cart_checkout_rounded,
                title: 'အဝယ်အော်ဒါ (PO)',
                subtitle: english
                    ? '${purchaseState.purchaseOrders.length} orders · ${purchaseState.openPoCount} pending receive'
                    : 'အော်ဒါ ${purchaseState.purchaseOrders.length} ခု · လက်ခံရန်ကျန် ${purchaseState.openPoCount} ခု',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PoViewModeToggle(
                      mode: _viewMode,
                      onChanged: (next) => setState(() => _viewMode = next),
                    ),
                    if (canManage) ...[
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        key: const Key('create_po_button'),
                        onPressed: _openCreatePoDialog,
                        icon: const Icon(Icons.add_shopping_cart, size: 17),
                        label: const Text('PO အသစ်'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              PosKpiStrip(
                tiles: [
                  PosKpiTile(
                    icon: Icons.list_alt_rounded,
                    label: english ? 'Total POs' : 'PO စုစုပေါင်း',
                    value: '${purchaseState.purchaseOrders.length}',
                    onTap: () => setState(() => _filter = _PoFilter.all),
                  ),
                  PosKpiTile(
                    icon: Icons.pending_actions_outlined,
                    label: english ? 'Pending Receive' : 'လက်ခံရန်ကျန်',
                    value: '${purchaseState.openPoCount}',
                    accentColor: purchaseState.openPoCount > 0
                        ? PosColors.warning
                        : PosColors.success,
                    onTap: () => setState(() => _filter = _PoFilter.open),
                  ),
                  PosKpiTile(
                    icon: Icons.request_quote_outlined,
                    label: english ? 'AP Payable' : 'ပေးရန်ကျန် (AP)',
                    value: formatMmk(purchaseState.totalPayable),
                    accentColor: purchaseState.totalPayable > 0
                        ? PosColors.danger
                        : PosColors.success,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: const InputDecoration(
                  hintText:
                      'PO နံပါတ်၊ Supplier သို့မဟုတ် ပစ္စည်းရှာရန်...',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.list_alt_rounded, size: 16),
                      label: Text(
                        'အားလုံး (${purchaseState.purchaseOrders.length})',
                      ),
                      selected: _filter == _PoFilter.all,
                      onSelected: (_) =>
                          setState(() => _filter = _PoFilter.all),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: const Icon(
                        Icons.pending_actions_outlined,
                        size: 16,
                      ),
                      label: Text(
                        'လက်ခံရန်ကျန် (${purchaseState.openPoCount})',
                      ),
                      selected: _filter == _PoFilter.open,
                      onSelected: (_) =>
                          setState(() => _filter = _PoFilter.open),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: const Icon(Icons.task_alt_rounded, size: 16),
                      label: const Text('လက်ခံပြီး'),
                      selected: _filter == _PoFilter.received,
                      onSelected: (_) =>
                          setState(() => _filter = _PoFilter.received),
                    ),
                    if (purchaseState.totalPayable > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'ပေးရန်ကျန် (AP): ${formatMmk(purchaseState.totalPayable)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PosColors.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              DateFilterBar(
                keyPrefix: 'po_date',
                value: _dateFilter,
                onChanged: (next) => setState(() => _dateFilter = next),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              final compact = _viewMode == _PoViewMode.compact;
              return RefreshIndicator(
                onRefresh: () => ref
                    .read(purchaseNotifierProvider.notifier)
                    .refreshPurchases(),
                child: orders.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 60),
                          _PurchaseEmptyState(
                            icon: Icons.shopping_cart_checkout,
                            text: 'အဝယ်အော်ဒါ (PO) မှတ်တမ်း မရှိသေးပါ။\n"PO အသစ်" မှ စတင်ဖွင့်နိုင်ပါသည်။',
                          ),
                        ],
                      )
                    : compact
                    ? ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        itemCount: orders.length + (wide ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (wide && index == 0) {
                            return const _PoTableHeader();
                          }
                          final itemIndex = index - (wide ? 1 : 0);
                          final po = orders[itemIndex];
                          return _CompactPurchaseOrderRow(
                            order: po,
                            wide: wide,
                            isFirst: !wide && itemIndex == 0,
                            isLast: itemIndex == orders.length - 1,
                            expanded: _expandedPoIds.contains(po.id),
                            canManage: canManage,
                            canPay: canPay,
                            onToggleExpand: () => _toggleExpanded(po.id),
                            onReceive: () => _openReceiveDialog(po),
                            onPayAp: () => _openPayApDialog(po),
                            onPrintLabels: () => _openPrintLabelsForPo(po),
                            onCancel: () => _cancelPo(po),
                          );
                        },
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(14),
                        itemCount: orders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final po = orders[index];
                          return _PurchaseOrderCard(
                            order: po,
                            canManage: canManage,
                            canPay: canPay,
                            onReceive: () => _openReceiveDialog(po),
                            onPayAp: () => _openPayApDialog(po),
                            onPrintLabels: () => _openPrintLabelsForPo(po),
                            onCancel: () => _cancelPo(po),
                          );
                        },
                      ),
              );
            },
          ),
        ),
      ],
    );
  }
}
