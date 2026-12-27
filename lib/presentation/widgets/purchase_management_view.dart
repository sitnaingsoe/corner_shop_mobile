// ignore_for_file: unused_element_parameter

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/barcode_label_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/purchase_entities.dart';
import '../../domain/usecases/calculate_weighted_average_cost_usecase.dart';
import '../../domain/utils/phone_validator.dart';
import '../providers/auth_provider.dart';
import '../providers/catalog_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/purchase_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'barcode_label_print_dialog.dart';
import 'date_filter_bar.dart';
import 'pos_ui_kit.dart';

enum _PoFilter { all, open, received }

enum _PoViewMode { compact, detailed }

final ButtonStyle _compactOutlinedActionStyle = OutlinedButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
);

final ButtonStyle _compactTonalActionStyle = FilledButton.styleFrom(
  backgroundColor: PosColors.primaryLight,
  foregroundColor: PosColors.primaryDark,
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
);

final ButtonStyle _compactDangerActionStyle = FilledButton.styleFrom(
  backgroundColor: PosColors.danger,
  foregroundColor: Colors.white,
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
);

class _PurchaseEmptyState extends StatelessWidget {
  const _PurchaseEmptyState({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(
            color: PosColors.surfaceMuted,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 26, color: PosColors.textMuted),
        ),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: PosColors.textSecondary,
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.text,
    this.color = PosColors.textSecondary,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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

class _PoViewModeToggle extends StatelessWidget {
  const _PoViewModeToggle({required this.mode, required this.onChanged});

  final _PoViewMode mode;
  final ValueChanged<_PoViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: PosColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegment(
            key: const Key('po_view_compact'),
            selected: mode == _PoViewMode.compact,
            icon: Icons.table_rows_outlined,
            tooltip: tr('ကျစ်လစ်စွာကြည့်မည်'),
            onTap: () => onChanged(_PoViewMode.compact),
          ),
          _buildSegment(
            key: const Key('po_view_detailed'),
            selected: mode == _PoViewMode.detailed,
            icon: Icons.view_agenda_outlined,
            tooltip: tr('အသေးစိတ်ကြည့်မည်'),
            onTap: () => onChanged(_PoViewMode.detailed),
          ),
        ],
      ),
    );
  }

  Widget _buildSegment({
    required Key key,
    required bool selected,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected ? PosShadows.card : null,
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected ? PosColors.primary : PosColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PoTableHeader extends StatelessWidget {
  const _PoTableHeader();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: PosColors.textSecondary,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 8, 12, 8),
      decoration: BoxDecoration(
        color: PosColors.surfaceMuted,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: Border.all(color: PosColors.border),
      ),
      child: const Row(
        children: [
          Expanded(child: Text('PO / Supplier', style: style)),
          SizedBox(width: 120, child: Text('အခြေအနေ', style: style)),
          SizedBox(width: 140, child: Text('တန်ဖိုး / AP', style: style)),
          SizedBox(width: 40),
        ],
      ),
    );
  }
}

class _CompactPurchaseOrderRow extends StatelessWidget {
  const _CompactPurchaseOrderRow({
    required this.order,
    required this.wide,
    required this.isFirst,
    required this.isLast,
    required this.expanded,
    required this.canManage,
    required this.canPay,
    required this.onToggleExpand,
    required this.onReceive,
    required this.onPayAp,
    required this.onPrintLabels,
    required this.onCancel,
  });

  final PurchaseOrder order;
  final bool wide;
  final bool isFirst;
  final bool isLast;
  final bool expanded;
  final bool canManage;
  final bool canPay;
  final VoidCallback onToggleExpand;
  final VoidCallback onReceive;
  final VoidCallback onPayAp;
  final VoidCallback onPrintLabels;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (order.status) {
      PurchaseOrderStatus.ordered => PosColors.primary,
      PurchaseOrderStatus.partiallyReceived => PosColors.warning,
      PurchaseOrderStatus.received => PosColors.success,
      PurchaseOrderStatus.cancelled => PosColors.textSecondary,
    };

    final totalOrderedQty = order.items.fold<double>(
      0,
      (sum, i) => sum + i.orderedQty,
    );
    final totalReceivedQty = order.items.fold<double>(
      0,
      (sum, i) => sum + i.receivedQty,
    );
    final receiveProgress = totalOrderedQty > 0
        ? (totalReceivedQty / totalOrderedQty).clamp(0.0, 1.0)
        : 0.0;

    final hasActions =
        (canManage && order.canReceive) ||
        (canPay && order.balanceDue > 0) ||
        order.receivedAmount > 0 ||
        (canManage && order.canCancel);

    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(12) : Radius.zero,
      bottom: isLast ? const Radius.circular(12) : Radius.zero,
    );

    final subtitleText =
        '${order.supplierName} · ${order.items.length} မျိုး · ${formatDateTime(order.createdAt)}';

    return Container(
      key: Key('po_card_${order.poNumber}'),
      decoration: BoxDecoration(
        color: expanded ? PosColors.surface : Colors.white,
        borderRadius: radius,
        border: Border(
          left: const BorderSide(color: PosColors.border),
          right: const BorderSide(color: PosColors.border),
          top: isFirst
              ? const BorderSide(color: PosColors.border)
              : BorderSide.none,
          bottom: const BorderSide(color: PosColors.border),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: Key('compact_po_row_${order.poNumber}'),
            onTap: onToggleExpand,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 3, color: statusColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        order.poNumber,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (!wide) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: statusColor.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                        child: Text(
                                          order.status.label,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: statusColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitleText,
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
                          if (wide) ...[
                            SizedBox(
                              width: 120,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        order.status.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: statusColor,
                                        ),
                                      ),
                                    ),
                                    if (order.status !=
                                        PurchaseOrderStatus.cancelled) ...[
                                      const SizedBox(height: 4),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(2),
                                        child: LinearProgressIndicator(
                                          value: receiveProgress,
                                          minHeight: 3,
                                          backgroundColor: PosColors.border,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                statusColor,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 140,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    formatMmk(order.orderedTotalAmount),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.textPrimary,
                                    ),
                                  ),
                                  if (order.balanceDue > 0)
                                    Text(
                                      'AP: ${formatMmk(order.balanceDue)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.danger,
                                      ),
                                    )
                                  else if (order.receivedAmount > 0)
                                    const Text(
                                      'ရှင်းပြီး',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: PosColors.success,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 40,
                              child: Icon(
                                expanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 20,
                                color: PosColors.textMuted,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  formatMmk(order.orderedTotalAmount),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                                if (order.balanceDue > 0)
                                  Text(
                                    'AP: ${formatMmk(order.balanceDue)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.danger,
                                    ),
                                  )
                                else if (order.receivedAmount > 0)
                                  const Text(
                                    'ရှင်းပြီး',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: PosColors.success,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              expanded ? Icons.expand_less : Icons.expand_more,
                              size: 18,
                              color: PosColors.textMuted,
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
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Container(
              key: Key('compact_po_details_${order.poNumber}'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: const BoxDecoration(
                color: PosColors.surface,
                border: Border(top: BorderSide(color: PosColors.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...order.items.map(
                    (item) => Container(
                      margin: const EdgeInsets.only(bottom: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.productName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: PosColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.conversionToBase > 1
                                ? '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName} (×${formatQty(item.conversionToBase)})'
                                : '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${formatMmk(item.unitCost)}/${item.unitName}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PosColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        'အော်ဒါတန်ဖိုး: ${formatMmk(order.orderedTotalAmount)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                      if (order.receivedAmount > 0)
                        Text(
                          'လက်ခံ: ${formatMmk(order.receivedAmount)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      if (order.receivedAmount > 0)
                        Text(
                          'ပေးပြီး: ${formatMmk(order.paidAmount)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PosColors.success,
                          ),
                        ),
                      if (order.receivedAmount > 0)
                        Text(
                          'ပေးရန်ကျန် (AP): ${formatMmk(order.balanceDue)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: order.balanceDue > 0
                                ? PosColors.danger
                                : PosColors.success,
                          ),
                        ),
                    ],
                  ),
                  if (hasActions) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (canManage && order.canReceive)
                          FilledButton.tonalIcon(
                            key: Key('receive_po_${order.poNumber}'),
                            onPressed: onReceive,
                            icon: const Icon(
                              Icons.move_to_inbox_outlined,
                              size: 16,
                            ),
                            label: const Text('ကုန်အဝင်လက်ခံ'),
                            style: _compactTonalActionStyle,
                          ),
                        if (canPay && order.balanceDue > 0)
                          FilledButton.icon(
                            key: Key('pay_po_${order.poNumber}'),
                            onPressed: onPayAp,
                            icon: const Icon(Icons.payments_outlined, size: 16),
                            label: const Text('AP ငွေချေ'),
                            style: _compactDangerActionStyle,
                          ),
                        if (order.receivedAmount > 0)
                          OutlinedButton.icon(
                            key: Key('print_po_labels_${order.poNumber}'),
                            onPressed: onPrintLabels,
                            icon: const Icon(Icons.qr_code_2, size: 16),
                            label: const Text('Barcode ထုတ်'),
                            style: _compactOutlinedActionStyle,
                          ),
                        if (canManage && order.canCancel)
                          TextButton(
                            onPressed: onCancel,
                            style: TextButton.styleFrom(
                              foregroundColor: PosColors.danger,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              minimumSize: const Size(0, 34),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('ပယ်ဖျက်'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            crossFadeState: expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 160),
          ),
        ],
      ),
    );
  }
}

class _PurchaseOrderCard extends StatelessWidget {
  const _PurchaseOrderCard({
    required this.order,
    required this.canManage,
    required this.canPay,
    required this.onReceive,
    required this.onPayAp,
    required this.onPrintLabels,
    required this.onCancel,
  });

  final PurchaseOrder order;
  final bool canManage;
  final bool canPay;
  final VoidCallback onReceive;
  final VoidCallback onPayAp;
  final VoidCallback onPrintLabels;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (order.status) {
      PurchaseOrderStatus.ordered => PosColors.primary,
      PurchaseOrderStatus.partiallyReceived => PosColors.warning,
      PurchaseOrderStatus.received => PosColors.success,
      PurchaseOrderStatus.cancelled => PosColors.textSecondary,
    };

    final isOpen = order.canReceive;
    final hasActions =
        (canManage && order.canReceive) ||
        (canPay && order.balanceDue > 0) ||
        order.receivedAmount > 0 ||
        (canManage && order.canCancel);

    return Container(
      key: Key('po_card_${order.poNumber}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOpen ? statusColor.withValues(alpha: 0.4) : PosColors.border,
        ),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  order.poNumber,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.textPrimary,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  order.status.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              _InfoPill(
                icon: Icons.local_shipping_outlined,
                text: order.supplierName,
              ),
              _InfoPill(
                icon: Icons.schedule_rounded,
                text: formatDateTime(order.createdAt),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...order.items.map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: PosColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PosColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.productName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: PosColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _InfoPill(
                        icon: Icons.inventory_2_outlined,
                        text: item.conversionToBase > 1
                            ? '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName} (= ${formatQty((item.receivedQty > 0 ? item.receivedQty : item.orderedQty) * item.conversionToBase)} လက်လီယူနစ်)'
                            : '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName}',
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${formatMmk(item.unitCost)} / ${item.unitName}',
                          textAlign: TextAlign.right,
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
          ),
          const SizedBox(height: 2),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: PosColors.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'အော်ဒါတန်ဖိုး: ${formatMmk(order.orderedTotalAmount)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textPrimary,
                  ),
                ),
                if (order.receivedAmount > 0)
                  Text(
                    'လက်ခံ: ${formatMmk(order.receivedAmount)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PosColors.textSecondary,
                    ),
                  ),
                if (order.receivedAmount > 0)
                  Text(
                    'ပေးပြီး: ${formatMmk(order.paidAmount)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PosColors.success,
                    ),
                  ),
                if (order.receivedAmount > 0)
                  Text(
                    'ပေးရန်ကျန် (AP): ${formatMmk(order.balanceDue)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: order.balanceDue > 0
                          ? PosColors.danger
                          : PosColors.success,
                    ),
                  ),
              ],
            ),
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
                if (canManage && order.canReceive)
                  FilledButton.tonalIcon(
                    key: Key('receive_po_${order.poNumber}'),
                    onPressed: onReceive,
                    icon: const Icon(Icons.move_to_inbox_outlined, size: 16),
                    label: const Text('ကုန်အဝင်လက်ခံ'),
                    style: _compactTonalActionStyle,
                  ),
                if (canPay && order.balanceDue > 0)
                  FilledButton.icon(
                    key: Key('pay_po_${order.poNumber}'),
                    onPressed: onPayAp,
                    icon: const Icon(Icons.payments_outlined, size: 16),
                    label: const Text('AP ငွေချေ'),
                    style: _compactDangerActionStyle,
                  ),
                if (order.receivedAmount > 0)
                  OutlinedButton.icon(
                    key: Key('print_po_labels_${order.poNumber}'),
                    onPressed: onPrintLabels,
                    icon: const Icon(Icons.qr_code_2, size: 16),
                    label: const Text('Barcode ထုတ်'),
                    style: _compactOutlinedActionStyle,
                  ),
                if (canManage && order.canCancel)
                  TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: PosColors.danger,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('ပယ်ဖျက်'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

enum SuppliersSectionMode { combined, suppliersOnly, accountsPayableOnly }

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
  DateFilterSelection _ledgerDateFilter = const DateFilterSelection.all();

  bool get _isApOnly =>
      widget.mode == SuppliersSectionMode.accountsPayableOnly;
  bool get _isSuppliersOnly =>
      widget.mode == SuppliersSectionMode.suppliersOnly;

  @override
  void initState() {
    super.initState();
    _tabIndex = _isApOnly ? 1 : 0;
  }

  @override
  void didUpdateWidget(covariant SuppliersSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.mode != oldWidget.mode) {
      _tabIndex = _isApOnly ? 1 : 0;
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

  Future<void> _openSupplierForm([Supplier? existing]) async {
    final saved = await showDialog<Supplier>(
      context: context,
      builder: (_) => SupplierFormDialog(existing: existing),
    );
    if (!mounted || saved == null) return;
    _showToast('Supplier "${saved.name}" သိမ်းဆည်းပြီးပါပြီ');
  }

  Future<void> _openPaySupplier(Supplier supplier) async {
    final entry = await showDialog<SupplierLedgerEntry>(
      context: context,
      builder: (_) => RecordSupplierPaymentDialog(supplier: supplier),
    );
    if (!mounted || entry == null) return;
    _showToast(
      '${supplier.name} သို့ ${formatMmk(entry.amount)} ပေးချေပြီး (ကျန် ${formatMmk(entry.balanceAfter)})',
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
    final role = ref.watch(authNotifierProvider.select((s) => s.session?.role));
    final canManage = role?.canManageSuppliersAndPurchases ?? false;
    final canPay = role?.canRecordSupplierPayment ?? false;
    final canDelete = role?.canDeleteSupplier ?? false;

    final filteredSuppliers = state.suppliers.where((s) {
      if (_payableOnly && s.payableBalance <= 0) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          (s.phone?.toLowerCase().contains(q) ?? false) ||
          (s.address?.toLowerCase().contains(q) ?? false);
    }).toList();

    final filteredLedger = state.supplierLedger.where((e) {
      if (!_ledgerDateFilter.matches(e.createdAt)) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return e.supplierName.toLowerCase().contains(q) ||
          (e.poNumber?.toLowerCase().contains(q) ?? false) ||
          (e.note?.toLowerCase().contains(q) ?? false);
    }).toList();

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
                    ? (ref.watch(appLanguageProvider) == AppLanguage.en
                          ? 'Track supplier balances & record payments'
                          : 'Supplier ပေးရန်ကျန်စာရင်းနှင့် ငွေပေးချေမှုများ')
                    : (ref.watch(appLanguageProvider) == AppLanguage.en
                          ? 'Manage suppliers & payable balances'
                          : 'Supplier များနှင့် ပေးရန်ကျန်စာရင်း စီမံခန့်ခွဲရန်'),
                trailing: canManage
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
                    label: ref.watch(appLanguageProvider) == AppLanguage.en
                        ? 'Total AP Payable'
                        : 'စုစုပေါင်း ပေးရန်ကျန် (AP)',
                    value: formatMmk(state.totalPayable),
                    accentColor: state.totalPayable > 0
                        ? PosColors.danger
                        : PosColors.success,
                  ),
                  PosKpiTile(
                    icon: Icons.warning_amber_rounded,
                    label: ref.watch(appLanguageProvider) == AppLanguage.en
                        ? 'With Payable'
                        : 'ပေးရန်ကျန်ရှိသူ',
                    value: '${state.indebtedSupplierCount}',
                    accentColor: state.indebtedSupplierCount > 0
                        ? PosColors.warning
                        : PosColors.success,
                  ),
                  PosKpiTile(
                    icon: Icons.storefront_outlined,
                    label: ref.watch(appLanguageProvider) == AppLanguage.en
                        ? 'Suppliers'
                        : 'Supplier စုစုပေါင်း',
                    value: '${state.suppliers.length}',
                  ),
                ],
              ),
              if (!_isSuppliersOnly && !_isApOnly) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: PosPillTabBar(
                    tabs: [
                      PosPillTab(
                        key: const Key('suppliers_tab_list'),
                        icon: Icons.local_shipping_outlined,
                        label: ref.watch(appLanguageProvider) == AppLanguage.en
                            ? 'Suppliers (${state.suppliers.length})'
                            : 'Supplier စာရင်း (${state.suppliers.length})',
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                      PosPillTab(
                        key: const Key('suppliers_tab_ledger'),
                        icon: Icons.receipt_long_outlined,
                        label: ref.watch(appLanguageProvider) == AppLanguage.en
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
                    width: 280,
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: tr('Supplier အမည်၊ ဖုန်း သို့မဟုတ် PO ရှာရန်...'),
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_tabIndex == 0)
                    FilterChip(
                      avatar: const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 16,
                      ),
                      label: const Text('ပေးရန်ကျန်သာ'),
                      selected: _payableOnly,
                      onSelected: (v) => setState(() => _payableOnly = v),
                    ),
                ],
              ),
              if (_tabIndex == 1) ...[
                const SizedBox(height: 8),
                DateFilterBar(
                  keyPrefix: 'ap_ledger_date',
                  value: _ledgerDateFilter,
                  onChanged: (next) => setState(() => _ledgerDateFilter = next),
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
                          children: const [
                            SizedBox(height: 60),
                            _PurchaseEmptyState(
                              icon: Icons.local_shipping_outlined,
                              text: 'Supplier စာရင်း မရှိသေးပါ။',
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(14),
                          itemCount: filteredSuppliers.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final s = filteredSuppliers[index];
                            return _SupplierCard(
                              supplier: s,
                              canManage: canManage,
                              canPay: canPay,
                              canDelete: canDelete,
                              onEdit: () => _openSupplierForm(s),
                              onPay: () => _openPaySupplier(s),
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

class _SupplierCard extends StatelessWidget {
  const _SupplierCard({
    required this.supplier,
    required this.canManage,
    required this.canPay,
    required this.onEdit,
    required this.onPay,
    this.canDelete = false,
    this.onDelete,
  });

  final Supplier supplier;
  final bool canManage;
  final bool canPay;
  final VoidCallback onEdit;
  final VoidCallback onPay;
  final bool canDelete;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = supplier;
    final hasPayable = s.hasPayable;
    final balanceColor = hasPayable ? PosColors.danger : PosColors.success;
    final hasActions = canManage || canDelete || (canPay && hasPayable);

    return Container(
      key: Key('supplier_card_${s.id}'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasPayable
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
                              Text(
                                s.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: PosColors.textPrimary,
                                ),
                              ),
                              if (s.phone != null &&
                                  s.phone!.trim().isNotEmpty) ...[
                                const SizedBox(height: 1),
                                Text(
                                  s.phone!.trim(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: PosColors.textSecondary,
                                  ),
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
                    if (s.address != null && s.address!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _InfoPill(
                        icon: Icons.location_on_outlined,
                        text: s.address!,
                      ),
                    ],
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
                              onPressed: onEdit,
                              icon: const Icon(Icons.edit_outlined, size: 16),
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

class _PoModalHeader extends StatelessWidget {
  const _PoModalHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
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
            child: Icon(icon, color: PosColors.primaryDark, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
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
            onPressed: onClose,
            tooltip: tr('ပိတ်မည်'),
            icon: const Icon(Icons.close, color: PosColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _PoStepSection extends StatelessWidget {
  const _PoStepSection({
    required this.step,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String step;
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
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
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: PosColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  step,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: PosColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PoErrorBanner extends StatelessWidget {
  const _PoErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PosColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: PosColors.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: PosColors.danger,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PoSummaryChip extends StatelessWidget {
  const _PoSummaryChip({
    required this.label,
    required this.value,
    this.valueColor = PosColors.textPrimary,
    this.backgroundColor = PosColors.surfaceMuted,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: backgroundColor,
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
}

IconData _paymentMethodIcon(PaymentMethod method) {
  return switch (method) {
    PaymentMethod.cash => Icons.payments_outlined,
    PaymentMethod.mobileWallet => Icons.account_balance_wallet_outlined,
    PaymentMethod.card => Icons.credit_card_outlined,
    PaymentMethod.bankTransfer => Icons.account_balance_outlined,
    PaymentMethod.credit => Icons.schedule_outlined,
  };
}

InputDecoration _poDropdownDecoration({
  required String labelText,
  Widget? prefixIcon,
  bool isDense = false,
}) {
  return InputDecoration(
    labelText: tr(labelText),
    prefixIcon: prefixIcon,
    isDense: isDense,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PosColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PosColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PosColors.primary, width: 1.5),
    ),
  );
}

Widget _buildPaymentMethodDropdown({
  required PaymentMethod value,
  required ValueChanged<PaymentMethod?> onChanged,
}) {
  final methods =
      PaymentMethod.values.where((m) => m != PaymentMethod.credit).toList();
  return DropdownButtonFormField<PaymentMethod>(
    initialValue: value,
    isExpanded: true,
    dropdownColor: Colors.white,
    borderRadius: BorderRadius.circular(14),
    menuMaxHeight: 320,
    icon: const Icon(
      Icons.keyboard_arrow_down_rounded,
      color: PosColors.textSecondary,
    ),
    decoration: _poDropdownDecoration(
      labelText: tr('ပေးချေမှုနည်းလမ်း'),
      isDense: true,
    ),
    selectedItemBuilder: (context) => methods
        .map(
          (m) => Row(
            children: [
              Icon(_paymentMethodIcon(m), size: 18, color: PosColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  m.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        )
        .toList(),
    items: methods
        .map(
          (m) => DropdownMenuItem(
            value: m,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: PosColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    _paymentMethodIcon(m),
                    size: 16,
                    color: m == value
                        ? PosColors.primary
                        : PosColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    m.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          m == value ? FontWeight.w700 : FontWeight.w500,
                      color: PosColors.textPrimary,
                    ),
                  ),
                ),
                if (m == value)
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: PosColors.primary,
                  ),
              ],
            ),
          ),
        )
        .toList(),
    onChanged: onChanged,
  );
}

class _PoDraftLine {
  _PoDraftLine({
    required this.product,
    required this.unit,
    required double qty,
    required int unitCost,
  }) : qtyController = TextEditingController(text: formatQty(qty)),
       costController = TextEditingController(text: unitCost.toString());

  Product product;
  ProductUnit unit;
  final TextEditingController qtyController;
  final TextEditingController costController;

  double get qty => double.tryParse(qtyController.text.trim()) ?? 0;
  int get unitCost => int.tryParse(costController.text.trim()) ?? 0;
  int get lineTotal => (qty * unitCost).round();

  void dispose() {
    qtyController.dispose();
    costController.dispose();
  }
}

class CreatePurchaseOrderDialog extends ConsumerStatefulWidget {
  const CreatePurchaseOrderDialog({super.key});

  @override
  ConsumerState<CreatePurchaseOrderDialog> createState() =>
      _CreatePurchaseOrderDialogState();
}

class _CreatePurchaseOrderDialogState
    extends ConsumerState<CreatePurchaseOrderDialog> {
  static const _wac = CalculateWeightedAverageCostUseCase();

  String? _supplierId;
  final List<_PoDraftLine> _lines = [];
  bool _receiveImmediately = true;
  final _paidNowController = TextEditingController(text: '0');
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  final _refController = TextEditingController();
  final _noteController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final suppliers = ref.read(purchaseNotifierProvider).suppliers;
    if (suppliers.isNotEmpty) {
      _supplierId = suppliers.first.id;
    }
    final products = ref.read(catalogNotifierProvider).products;
    if (products.isNotEmpty) {
      _addProduct(products.first);
    }
  }

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    _paidNowController.dispose();
    _refController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _addProduct(Product p) {
    final unit = p.preferredPurchaseUnit ?? p.defaultUnit;
    final defaultCost = (p.costPrice * unit.conversionToBase).round();
    final defaultQty = unit.conversionToBase > 1 ? 1.0 : 10.0;
    _lines.add(
      _PoDraftLine(
        product: p,
        unit: unit,
        qty: defaultQty,
        unitCost: defaultCost,
      ),
    );
  }

  Future<void> _openQuickPackagingUnitDialog(int lineIndex) async {
    final line = _lines[lineIndex];
    final result =
        await showDialog<({Product product, ProductUnit? unit})>(
          context: context,
          builder: (_) => _QuickPackagingUnitDialog(product: line.product),
        );
    if (result == null || !mounted) return;
    setState(() {
      final newProd = result.product;
      for (final l in _lines) {
        if (l.product.id == newProd.id) {
          l.product = newProd;
          final stillExists = newProd.units.any((u) => u.id == l.unit.id);
          if (!stillExists) {
            final fallback = newProd.defaultUnit;
            l.unit = fallback;
            l.costController.text =
                (newProd.costPrice * fallback.conversionToBase)
                    .round()
                    .toString();
          } else {
            l.unit = newProd.units.firstWhere((u) => u.id == l.unit.id);
          }
        }
      }
      if (result.unit != null) {
        final selectedUnit = result.unit!;
        line.unit = selectedUnit;
        line.costController.text =
            (newProd.costPrice * selectedUnit.conversionToBase)
                .round()
                .toString();
      }
    });
  }

  int get _grandTotal => _lines.fold<int>(0, (sum, l) => sum + l.lineTotal);

  Future<void> _quickAddSupplier() async {
    final created = await showDialog<Supplier>(
      context: context,
      builder: (_) => const SupplierFormDialog(),
    );
    if (created != null && mounted) {
      setState(() => _supplierId = created.id);
    }
  }

  Future<void> _openProductPicker(List<Product> products) async {
    final addedIds = _lines.map((l) => l.product.id).toSet();
    final picked = await showDialog<Product>(
      context: context,
      builder: (_) => _SearchableProductPickerDialog(
        products: products,
        addedProductIds: addedIds,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _addProduct(picked));
    }
  }

  Future<void> _submit() async {
    if (_supplierId == null) {
      setState(() => _error = 'Supplier ရွေးချယ်ပါ။');
      return;
    }
    if (_lines.isEmpty) {
      setState(() => _error = 'ပစ္စည်း အနည်းဆုံး ၁ မျိုး ထည့်သွင်းပါ။');
      return;
    }
    final inputs = <CreatePurchaseOrderItemInput>[];
    for (final l in _lines) {
      if (l.qty <= 0) {
        setState(() => _error = '${l.product.name} အရေအတွက် 0 ထက် ကြီးရပါမည်။');
        return;
      }
      if (l.unitCost < 0) {
        setState(() => _error = '${l.product.name} အရင်းဈေး 0 ထက် မနည်းရပါ။');
        return;
      }
      inputs.add(
        CreatePurchaseOrderItemInput(
          productId: l.product.id,
          unitId: l.unit.id,
          qty: l.qty,
          unitCost: l.unitCost,
        ),
      );
    }

    final paidNow = _receiveImmediately
        ? (int.tryParse(_paidNowController.text.trim()) ?? 0)
        : 0;
    if (paidNow < 0 || (_receiveImmediately && paidNow > _grandTotal)) {
      setState(
        () => _error =
            'ပေးငွေသည် စုစုပေါင်း (${formatMmk(_grandTotal)}) ထက် မကျော်ရပါ။',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .createPurchaseOrder(
          supplierId: _supplierId!,
          items: inputs,
          note: _noteController.text.trim(),
          receiveImmediately: _receiveImmediately,
          paidNow: paidNow,
          paymentMethod: _paymentMethod,
          referenceNo: _refController.text.trim(),
        );

    if (!mounted) return;
    if (res.error != null) {
      setState(() {
        _submitting = false;
        _error = res.error;
      });
      return;
    }
    Navigator.of(context).pop(res.order);
  }

  Widget _buildLineItemCard(
    int idx,
    _PoDraftLine line,
    bool narrow,
    bool english,
  ) {
    final isBulk = line.unit.conversionToBase > 1;
    final recvBase = line.qty * line.unit.conversionToBase;
    final perBaseIncomingCost = isBulk && line.unit.conversionToBase > 0
        ? (line.unitCost / line.unit.conversionToBase).round()
        : line.unitCost;
    final previewCost = _wac.execute(
      currentStockBase: line.product.stockOnHand,
      currentCostPrice: line.product.costPrice,
      receivedBaseQty: recvBase,
      totalIncomingCostMmk: line.lineTotal,
    );
    final costChanged = previewCost != line.product.costPrice;

    final unitField = DropdownButtonFormField<String>(
      key: ValueKey(
        '${line.product.id}_${line.unit.id}_${line.product.units.length}',
      ),
      initialValue: line.unit.id,
      isExpanded: true,
      isDense: true,
      dropdownColor: Colors.white,
      borderRadius: BorderRadius.circular(14),
      menuMaxHeight: 300,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: PosColors.textSecondary,
      ),
      decoration: _poDropdownDecoration(
        labelText: tr('အဝယ်ယူနစ်'),
        isDense: true,
      ),
      selectedItemBuilder: (context) => line.product.units
          .map(
            (u) => Align(
              alignment: Alignment.centerLeft,
              child: Text(
                u.isBase
                    ? '${u.unitName} (${english ? 'Retail' : 'လက်လီ'})'
                    : '${u.unitName} (1=${formatQty(u.conversionToBase)})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textPrimary,
                ),
              ),
            ),
          )
          .toList(),
      items: line.product.units
          .map(
            (u) => DropdownMenuItem(
              value: u.id,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      u.unitName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: u.id == line.unit.id
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: u.isBase
                          ? PosColors.surfaceMuted
                          : PosColors.primaryLight.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      u.isBase
                          ? (english ? 'Retail' : 'လက်လီ')
                          : '1=${formatQty(u.conversionToBase)} ${line.product.baseUnitName}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: u.isBase
                            ? PosColors.textSecondary
                            : PosColors.primaryDark,
                      ),
                    ),
                  ),
                  if (u.id == line.unit.id) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: PosColors.primary,
                    ),
                  ],
                ],
              ),
            ),
          )
          .toList(),
      onChanged: (unitId) {
        if (unitId == null) return;
        final nextUnit = line.product.units.firstWhere((u) => u.id == unitId);
        setState(() {
          line.unit = nextUnit;
          line.costController.text =
              (line.product.costPrice * nextUnit.conversionToBase)
                  .round()
                  .toString();
        });
      },
    );

    final qtyField = TextField(
      key: Key('po_line_qty_$idx'),
      controller: line.qtyController,
      onChanged: (_) => setState(() {}),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: english
            ? 'Qty (${line.unit.unitName})'
            : 'အရေအတွက် (${line.unit.unitName})',
        isDense: true,
      ),
    );

    final costField = TextField(
      key: Key('po_line_cost_$idx'),
      controller: line.costController,
      onChanged: (_) => setState(() {}),
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: english
            ? 'Cost / ${line.unit.unitName} (MMK)'
            : '၁ ${line.unit.unitName} အရင်း (ကျပ်)',
        isDense: true,
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: PosColors.border),
                ),
                child: Text(
                  '${idx + 1}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _InfoPill(
                          icon: Icons.qr_code_2_outlined,
                          text: line.product.sku,
                        ),
                        _InfoPill(
                          icon: Icons.inventory_2_outlined,
                          text: english
                              ? 'In stock: ${formatQty(line.product.stockOnHand)} ${line.product.baseUnitName}'
                              : 'လက်ရှိ: ${formatQty(line.product.stockOnHand)} ${line.product.baseUnitName}',
                        ),
                        _InfoPill(
                          icon: Icons.sell_outlined,
                          text: english
                              ? 'Retail: ${formatMmk(line.product.defaultUnit.retailPrice)}'
                              : 'ရောင်းဈေး: ${formatMmk(line.product.defaultUnit.retailPrice)}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_lines.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('ဖယ်ရှားမည်'),
                  onPressed: () {
                    setState(() {
                      _lines.removeAt(idx).dispose();
                    });
                  },
                  icon: const Icon(
                    Icons.delete_outline,
                    color: PosColors.danger,
                    size: 20,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: Key('po_add_pkg_unit_$idx'),
              onPressed: () => _openQuickPackagingUnitDialog(idx),
              icon: const Icon(Icons.add_box_outlined, size: 15),
              label: const Text('ဖာ/ကတ် ယူနစ် စီမံရန် (+ / ပြင် / ဖျက်)'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: PosColors.primaryDark,
                backgroundColor: PosColors.primaryLight.withValues(alpha: 0.65),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (narrow) ...[
            unitField,
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: qtyField),
                const SizedBox(width: 8),
                Expanded(child: costField),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(flex: 3, child: unitField),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: qtyField),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: costField),
              ],
            ),
          if (isBulk) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: PosColors.primaryLight.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: PosColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.swap_horiz_rounded,
                    size: 16,
                    color: PosColors.primaryDark,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      english
                          ? 'Stock in: +${formatQty(recvBase)} ${line.product.baseUnitName} '
                                '(${formatQty(line.qty)} × ${formatQty(line.unit.conversionToBase)}) · '
                                'Cost / ${line.product.baseUnitName}: ${formatMmk(perBaseIncomingCost)}'
                          : 'Stock အဝင်: +${formatQty(recvBase)} ${line.product.baseUnitName} '
                                '(${formatQty(line.qty)} × ${formatQty(line.unit.conversionToBase)}) · '
                                '၁ ${line.product.baseUnitName} အရင်း: ${formatMmk(perBaseIncomingCost)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, color: PosColors.border),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    costChanged
                        ? Icons.trending_flat_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 15,
                    color: PosColors.primary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      english
                          ? 'Avg cost (COGS): ${formatMmk(line.product.costPrice)} → ${formatMmk(previewCost)} / ${line.product.baseUnitName}'
                          : 'ပျမ်းမျှအရင်း (COGS): ${formatMmk(line.product.costPrice)} → ${formatMmk(previewCost)} / ${line.product.baseUnitName}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PosColors.border),
                ),
                child: Text(
                  english
                      ? 'Subtotal: ${formatMmk(line.lineTotal)}'
                      : 'သင့်ငွေ: ${formatMmk(line.lineTotal)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final suppliers = ref.watch(purchaseNotifierProvider).suppliers;
    final products = ref.watch(catalogNotifierProvider).products;
    final total = _grandTotal;
    final paidNow = _receiveImmediately
        ? (int.tryParse(_paidNowController.text.trim()) ?? 0)
        : 0;
    final apIncrease = (total - paidNow).clamp(0, total);
    final totalBaseUnits = _lines.fold<double>(
      0,
      (sum, l) => sum + (l.qty * l.unit.conversionToBase),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.add_shopping_cart_rounded,
              title: 'အဝယ်အော်ဒါ အသစ်',
              subtitle:
                  'Supplier ရွေး၊ ပစ္စည်းထည့်၊ ငွေပေးချေမှု အဆင့်ဆင့်ဖြည့်ပါ',
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, color: PosColors.border),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final narrow = constraints.maxWidth < 520;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Step 1: Supplier
                        _PoStepSection(
                          step: '1',
                          title: 'Supplier',
                          subtitle: 'မည်သည့်ဆိုင်/ကုမ္ပဏီထံမှ ဝယ်ယူမလဲ ရွေးပါ',
                          child: Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: const Key('po_supplier_dropdown'),
                                  initialValue: _supplierId,
                                  isExpanded: true,
                                  dropdownColor: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  menuMaxHeight: 340,
                                  itemHeight: 54,
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: PosColors.textSecondary,
                                  ),
                                  decoration: _poDropdownDecoration(
                                    labelText: 'Supplier',
                                    prefixIcon: const Icon(
                                      Icons.storefront_outlined,
                                      size: 20,
                                      color: PosColors.primary,
                                    ),
                                  ),
                                  selectedItemBuilder: (context) => suppliers
                                      .map(
                                        (s) => Align(
                                          alignment: Alignment.centerLeft,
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
                                      )
                                      .toList(),
                                  items: suppliers
                                      .map(
                                        (s) => DropdownMenuItem(
                                          value: s.id,
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 32,
                                                height: 32,
                                                decoration: BoxDecoration(
                                                  color: s.id == _supplierId
                                                      ? PosColors.primaryLight
                                                      : PosColors.surfaceMuted,
                                                  borderRadius:
                                                      BorderRadius.circular(9),
                                                ),
                                                child: Icon(
                                                  Icons.storefront_outlined,
                                                  size: 17,
                                                  color: s.id == _supplierId
                                                      ? PosColors.primaryDark
                                                      : PosColors.textSecondary,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      s.name,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            s.id == _supplierId
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                        color: PosColors
                                                            .textPrimary,
                                                      ),
                                                    ),
                                                    if ((s.phone ?? '')
                                                        .trim()
                                                        .isNotEmpty)
                                                      Text(
                                                        s.phone!.trim(),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                          color: PosColors
                                                              .textMuted,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              if (s.payableBalance > 0) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: PosColors.danger
                                                        .withValues(
                                                          alpha: 0.1,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    'AP: ${formatMmk(s.payableBalance)}',
                                                    style: const TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: PosColors.danger,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              if (s.id == _supplierId) ...[
                                                const SizedBox(width: 6),
                                                const Icon(
                                                  Icons.check_rounded,
                                                  size: 18,
                                                  color: PosColors.primary,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) =>
                                      setState(() => _supplierId = v),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: tr('Supplier အသစ်ထည့်'),
                                onPressed: _quickAddSupplier,
                                icon: const Icon(Icons.add_business_outlined),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Step 2: Items
                        _PoStepSection(
                          step: '2',
                          title: 'ဝယ်ယူမည့် ပစ္စည်းများ',
                          subtitle: english
                              ? '${_lines.length} items · Total ${formatQty(totalBaseUnits)} base units'
                              : '${_lines.length} မျိုး · စုစုပေါင်း ${formatQty(totalBaseUnits)} ယူနစ် (အခြေခံ)',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (products.isNotEmpty) ...[
                                Material(
                                  color: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: const BorderSide(
                                      color: PosColors.border,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    key: const Key('po_add_product_dropdown'),
                                    onTap: () => _openProductPicker(products),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.search_rounded,
                                            color: PosColors.primary,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              english
                                                  ? 'Search & add product (name, SKU, barcode)...'
                                                  : 'ပစ္စည်းရှာပြီး ထပ်ထည့်ရန် (အမည်၊ SKU၊ ဘားကုဒ်)...',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: PosColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: PosColors.primaryLight,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.add,
                                                  size: 14,
                                                  color: PosColors.primaryDark,
                                                ),
                                                const SizedBox(width: 2),
                                                Text(
                                                  english ? 'Add' : 'ထည့်',
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        PosColors.primaryDark,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (_lines.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: _PurchaseEmptyState(
                                    icon: Icons.inventory_2_outlined,
                                    text: 'အပေါ်မှ ပစ္စည်းရွေးပြီး ထည့်သွင်းပါ',
                                  ),
                                )
                              else
                                ...List.generate(
                                  _lines.length,
                                  (idx) => _buildLineItemCard(
                                    idx,
                                    _lines[idx],
                                    narrow,
                                    english,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Step 3: Receive mode & payment
                        _PoStepSection(
                          step: '3',
                          title: 'Stock လက်ခံမှုနှင့် ငွေပေးချေမှု',
                          subtitle: _receiveImmediately
                              ? 'ယခုချက်ချင်း Stock တိုးပြီး ပျမ်းမျှအရင်း Update လုပ်မည်'
                              : 'အော်ဒါသာတင်ထားပြီး နောက်မှ ကုန်အဝင်လက်ခံမည်',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Material(
                                color: _receiveImmediately
                                    ? PosColors.primaryLight.withValues(
                                        alpha: 0.4,
                                      )
                                    : PosColors.surfaceMuted,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: _receiveImmediately
                                        ? PosColors.primary.withValues(
                                            alpha: 0.35,
                                          )
                                        : PosColors.border,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: SwitchListTile.adaptive(
                                  key: const Key(
                                    'po_receive_immediately_switch',
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 2,
                                  ),
                                  title: const Text(
                                    'ပစ္စည်းတစ်ခါတည်း Stock ထဲ လက်ခံမည်',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  subtitle: Text(
                                    _receiveImmediately
                                        ? 'Stock တိုးပြီး COGS ကို အလိုအလျောက် Update လုပ်ပါမည်'
                                        : 'ပိတ်ထားပါက PO အော်ဒါအနေဖြင့်သာ သိမ်းဆည်းပါမည်',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  value: _receiveImmediately,
                                  onChanged: (v) =>
                                      setState(() => _receiveImmediately = v),
                                ),
                              ),
                              if (_receiveImmediately) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  key: const Key('po_paid_now_field'),
                                  controller: _paidNowController,
                                  onChanged: (_) => setState(() {}),
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: tr('ယခုပေးချေငွေ (ကျပ်)'),
                                    prefixIcon: const Icon(
                                      Icons.payments_outlined,
                                      size: 20,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    ActionChip(
                                      avatar: const Icon(
                                        Icons.check_circle_outline,
                                        size: 16,
                                        color: PosColors.success,
                                      ),
                                      label: Text(
                                        english
                                            ? 'Pay full (${formatMmk(total)})'
                                            : 'အပြည့်ပေး (${formatMmk(total)})',
                                      ),
                                      onPressed: () {
                                        _paidNowController.text =
                                            total.toString();
                                        setState(() {});
                                      },
                                    ),
                                    ActionChip(
                                      avatar: const Icon(
                                        Icons.schedule_outlined,
                                        size: 16,
                                        color: PosColors.warning,
                                      ),
                                      label: const Text('အကြွေး (0)'),
                                      onPressed: () {
                                        _paidNowController.text = '0';
                                        setState(() {});
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (narrow) ...[
                                  _buildPaymentMethodDropdown(
                                    value: _paymentMethod,
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _paymentMethod = v);
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _refController,
                                    decoration: InputDecoration(
                                      labelText: tr('ပြေစာအမှတ်'),
                                      isDense: true,
                                    ),
                                  ),
                                ] else
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _buildPaymentMethodDropdown(
                                          value: _paymentMethod,
                                          onChanged: (v) {
                                            if (v != null) {
                                              setState(
                                                () => _paymentMethod = v,
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: _refController,
                                          decoration: InputDecoration(
                                            labelText: tr('ပြေစာအမှတ်'),
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                              const SizedBox(height: 12),
                              TextField(
                                controller: _noteController,
                                decoration: InputDecoration(
                                  labelText: tr('မှတ်ချက်'),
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
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          _PoErrorBanner(message: _error!),
                        ],
                      ],
                    ),
                  );
                },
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _PoSummaryChip(
                        label: english
                            ? 'Total (${_lines.length} items)'
                            : 'စုစုပေါင်း (${_lines.length} မျိုး)',
                        value: formatMmk(total),
                        valueColor: PosColors.textPrimary,
                      ),
                      if (_receiveImmediately) ...[
                        _PoSummaryChip(
                          label: 'ယခုပေးငွေ',
                          value: formatMmk(paidNow),
                          valueColor: PosColors.primaryDark,
                          backgroundColor: PosColors.primaryLight.withValues(
                            alpha: 0.45,
                          ),
                        ),
                        _PoSummaryChip(
                          label: apIncrease > 0
                              ? 'AP ပေးရန်ကျန်တိုးမည်'
                              : 'အပြည့်ပေးချေပြီး',
                          value: formatMmk(apIncrease),
                          valueColor: apIncrease > 0
                              ? PosColors.danger
                              : PosColors.success,
                          backgroundColor: apIncrease > 0
                              ? PosColors.danger.withValues(alpha: 0.08)
                              : PosColors.success.withValues(alpha: 0.08),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('မလုပ်တော့ပါ'),
                      ),
                      FilledButton.icon(
                        key: const Key('submit_po_button'),
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                _receiveImmediately
                                    ? Icons.inventory_rounded
                                    : Icons.send_rounded,
                                size: 18,
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                        ),
                        label: Text(
                          _submitting
                              ? 'သိမ်းဆည်းနေသည်...'
                              : _receiveImmediately
                              ? 'PO ဖွင့်ပြီး ကုန်အဝင်လက်ခံမည်'
                              : 'အဝယ်အော်ဒါ တင်မည်',
                        ),
                      ),
                    ],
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

class ReceivePurchaseOrderDialog extends ConsumerStatefulWidget {
  const ReceivePurchaseOrderDialog({super.key, required this.order});

  final PurchaseOrder order;

  @override
  ConsumerState<ReceivePurchaseOrderDialog> createState() =>
      _ReceivePurchaseOrderDialogState();
}

class _ReceivePurchaseOrderDialogState
    extends ConsumerState<ReceivePurchaseOrderDialog> {
  static const _wac = CalculateWeightedAverageCostUseCase();

  late final Map<String, TextEditingController> _qtyControllers;
  late final Map<String, TextEditingController> _costControllers;
  final _paidNowController = TextEditingController(text: '0');
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  final _refController = TextEditingController();
  final _noteController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qtyControllers = {
      for (final item in widget.order.items)
        item.id: TextEditingController(text: formatQty(item.remainingQty)),
    };
    _costControllers = {
      for (final item in widget.order.items)
        item.id: TextEditingController(text: item.unitCost.toString()),
    };
  }

  @override
  void dispose() {
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    for (final c in _costControllers.values) {
      c.dispose();
    }
    _paidNowController.dispose();
    _refController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _batchValue {
    var total = 0;
    for (final item in widget.order.items) {
      final qty = double.tryParse(_qtyControllers[item.id]!.text.trim()) ?? 0;
      final cost = int.tryParse(_costControllers[item.id]!.text.trim()) ?? 0;
      if (qty > 0 && cost >= 0) {
        total += (qty * cost).round();
      }
    }
    return total;
  }

  Future<void> _submit() async {
    final inputs = <ReceivePurchaseItemInput>[];
    for (final item in widget.order.items) {
      if (item.isFullyReceived) continue;
      final qty = double.tryParse(_qtyControllers[item.id]!.text.trim()) ?? 0;
      final cost = int.tryParse(_costControllers[item.id]!.text.trim()) ?? 0;
      if (qty <= 0) continue;
      if (qty > item.remainingQty + 0.0001) {
        setState(
          () => _error =
              '${item.productName} လက်ခံအရေအတွက်သည် ကျန် (${formatQty(item.remainingQty)}) ထက် မကျော်ရပါ။',
        );
        return;
      }
      inputs.add(
        ReceivePurchaseItemInput(
          purchaseOrderItemId: item.id,
          receiveQty: qty,
          unitCostOverride: cost,
        ),
      );
    }
    if (inputs.isEmpty) {
      setState(() => _error = 'လက်ခံမည့် ပစ္စည်းအရေအတွက် ထည့်သွင်းပါ။');
      return;
    }

    final paidNow = int.tryParse(_paidNowController.text.trim()) ?? 0;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .receivePurchaseOrder(
          purchaseOrderId: widget.order.id,
          items: inputs,
          paidNow: paidNow,
          paymentMethod: _paymentMethod,
          referenceNo: _refController.text.trim(),
          note: _noteController.text.trim(),
        );
    if (!mounted) return;
    if (res.error != null || res.order == null) {
      setState(() {
        _submitting = false;
        _error = res.error ?? 'ကုန်အဝင်လက်ခံမှု မအောင်မြင်ပါ။';
      });
      return;
    }
    Navigator.of(context)
        .pop((order: res.order!, costUpdates: res.costUpdates));
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final products = ref.watch(catalogNotifierProvider).products;
    final byId = {for (final p in products) p.id: p};
    final remainingItems =
        widget.order.items.where((i) => !i.isFullyReceived).toList();
    final batchTotal = _batchValue;
    final paidNow = int.tryParse(_paidNowController.text.trim()) ?? 0;
    final apIncrease = (batchTotal - paidNow).clamp(0, batchTotal);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.move_to_inbox_rounded,
              title: english
                  ? 'Receive ${widget.order.poNumber}'
                  : '${widget.order.poNumber} ကုန်အဝင်လက်ခံရန်',
              subtitle: english
                  ? '${widget.order.supplierName} · ${remainingItems.length} items remaining'
                  : '${widget.order.supplierName} · လက်ခံရန်ကျန် ${remainingItems.length} မျိုး',
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, color: PosColors.border),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final narrow = constraints.maxWidth < 480;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Step 1: Items to receive
                        _PoStepSection(
                          step: '1',
                          title: 'လက်ခံမည့် ပစ္စည်းများ',
                          subtitle:
                              'ရောက်ရှိလာသည့် အရေအတွက်နှင့် အရင်းဈေးကို စစ်ဆေးပါ',
                          child: Column(
                            children: remainingItems.map((item) {
                              final product = byId[item.productId];
                              final qty =
                                  double.tryParse(
                                    _qtyControllers[item.id]!.text.trim(),
                                  ) ??
                                  0;
                              final unitCost =
                                  int.tryParse(
                                    _costControllers[item.id]!.text.trim(),
                                  ) ??
                                  0;
                              final isBulk = item.conversionToBase > 1;
                              final recvBase = qty * item.conversionToBase;
                              final incomingTotal = (qty * unitCost).round();
                              final newCost = product == null
                                  ? unitCost
                                  : _wac.execute(
                                      currentStockBase: product.stockOnHand,
                                      currentCostPrice: product.costPrice,
                                      receivedBaseQty: recvBase,
                                      totalIncomingCostMmk: incomingTotal,
                                    );

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: PosColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: PosColors.border),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.productName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                              color: PosColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: PosColors.warning
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            english
                                                ? 'Remaining: ${formatQty(item.remainingQty)} ${item.unitName}'
                                                : 'ကျန်: ${formatQty(item.remainingQty)} ${item.unitName}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.warning,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    if (narrow) ...[
                                      TextField(
                                        key: Key('receive_qty_${item.sku}'),
                                        controller: _qtyControllers[item.id],
                                        onChanged: (_) => setState(() {}),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: InputDecoration(
                                          labelText: english
                                              ? 'Receive qty (${item.unitName})'
                                              : 'လက်ခံအရေအတွက် (${item.unitName})',
                                          isDense: true,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      TextField(
                                        key: Key('receive_cost_${item.sku}'),
                                        controller: _costControllers[item.id],
                                        onChanged: (_) => setState(() {}),
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: english
                                              ? 'Unit cost / ${item.unitName}'
                                              : 'အရင်းဈေး / ${item.unitName}',
                                          isDense: true,
                                        ),
                                      ),
                                    ] else
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              key: Key(
                                                'receive_qty_${item.sku}',
                                              ),
                                              controller:
                                                  _qtyControllers[item.id],
                                              onChanged: (_) => setState(() {}),
                                              keyboardType:
                                                  const TextInputType.numberWithOptions(
                                                    decimal: true,
                                                  ),
                                              decoration: InputDecoration(
                                                labelText: english
                                                    ? 'Receive qty (${item.unitName})'
                                                    : 'လက်ခံအရေအတွက် (${item.unitName})',
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              key: Key(
                                                'receive_cost_${item.sku}',
                                              ),
                                              controller:
                                                  _costControllers[item.id],
                                              onChanged: (_) => setState(() {}),
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: InputDecoration(
                                                labelText: english
                                                    ? 'Unit cost / ${item.unitName}'
                                                    : 'အရင်းဈေး / ${item.unitName}',
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    if (isBulk) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        english
                                            ? 'Stock in: +${formatQty(recvBase)} ${product?.baseUnitName ?? ''}'
                                            : 'Stock အဝင်: +${formatQty(recvBase)} ${product?.baseUnitName ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.primaryDark,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    const Divider(
                                      height: 1,
                                      color: PosColors.border,
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        if (product != null)
                                          Text(
                                            english
                                                ? 'Avg cost (COGS): ${formatMmk(product.costPrice)} → ${formatMmk(newCost)} / ${product.baseUnitName}'
                                                : 'COGS ပျမ်းမျှအရင်း: ${formatMmk(product.costPrice)} → ${formatMmk(newCost)} / ${product.baseUnitName}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: PosColors.primary,
                                            ),
                                          ),
                                        Text(
                                          english
                                              ? 'Subtotal: ${formatMmk(incomingTotal)}'
                                              : 'သင့်ငွေ: ${formatMmk(incomingTotal)}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: PosColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Step 2: Payment & note
                        _PoStepSection(
                          step: '2',
                          title: 'ငွေပေးချေမှုနှင့် မှတ်ချက်',
                          subtitle:
                              'ယခုပေးငွေ ဖြည့်ပါ (မပေးသေးပါက 0 ထားနိုင်သည်)',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                key: const Key('receive_paid_now_field'),
                                controller: _paidNowController,
                                onChanged: (_) => setState(() {}),
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: tr('ယခုပေးချေငွေ (ကျပ်)'),
                                  prefixIcon: const Icon(
                                    Icons.payments_outlined,
                                    size: 20,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ActionChip(
                                    avatar: const Icon(
                                      Icons.check_circle_outline,
                                      size: 16,
                                      color: PosColors.success,
                                    ),
                                    label: Text(
                                      english
                                          ? 'Pay full (${formatMmk(batchTotal)})'
                                          : 'အပြည့်ပေး (${formatMmk(batchTotal)})',
                                    ),
                                    onPressed: () {
                                      _paidNowController.text =
                                          batchTotal.toString();
                                      setState(() {});
                                    },
                                  ),
                                  ActionChip(
                                    avatar: const Icon(
                                      Icons.schedule_outlined,
                                      size: 16,
                                      color: PosColors.warning,
                                    ),
                                    label: const Text('အကြွေး (0)'),
                                    onPressed: () {
                                      _paidNowController.text = '0';
                                      setState(() {});
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (narrow) ...[
                                _buildPaymentMethodDropdown(
                                  value: _paymentMethod,
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _paymentMethod = v);
                                    }
                                  },
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _refController,
                                  decoration: InputDecoration(
                                    labelText: tr('ပြေစာအမှတ်'),
                                    isDense: true,
                                  ),
                                ),
                              ] else
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPaymentMethodDropdown(
                                        value: _paymentMethod,
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => _paymentMethod = v);
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: _refController,
                                        decoration: InputDecoration(
                                          labelText: tr('ပြေစာအမှတ်'),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _noteController,
                                decoration: InputDecoration(
                                  labelText: tr('မှတ်ချက်'),
                                  prefixIcon: Icon(
                                    Icons.notes_outlined,
                                    size: 20,
                                  ),
                                  isDense: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          _PoErrorBanner(message: _error!),
                        ],
                      ],
                    ),
                  );
                },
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _PoSummaryChip(
                        label: 'လက်ခံတန်ဖိုး',
                        value: formatMmk(batchTotal),
                      ),
                      _PoSummaryChip(
                        label: 'ယခုပေးငွေ',
                        value: formatMmk(paidNow),
                        valueColor: PosColors.primaryDark,
                        backgroundColor: PosColors.primaryLight.withValues(
                          alpha: 0.45,
                        ),
                      ),
                      _PoSummaryChip(
                        label: 'AP ပေးရန်ကျန်',
                        value: formatMmk(apIncrease),
                        valueColor: apIncrease > 0
                            ? PosColors.danger
                            : PosColors.success,
                        backgroundColor: apIncrease > 0
                            ? PosColors.danger.withValues(alpha: 0.08)
                            : PosColors.success.withValues(alpha: 0.08),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('မလုပ်တော့ပါ'),
                      ),
                      FilledButton.icon(
                        key: const Key('confirm_receive_po_button'),
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.task_alt_rounded, size: 18),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                        ),
                        label: Text(
                          _submitting
                              ? 'လက်ခံနေသည်...'
                              : 'ကုန်အဝင်လက်ခံ & COGS Update',
                        ),
                      ),
                    ],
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

class SupplierFormDialog extends ConsumerStatefulWidget {
  const SupplierFormDialog({super.key, this.existing});

  final Supplier? existing;

  @override
  ConsumerState<SupplierFormDialog> createState() => _SupplierFormDialogState();
}

class _SupplierFormDialogState extends ConsumerState<SupplierFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _noteController;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _phoneController = TextEditingController(
      text: widget.existing?.phone ?? '',
    );
    _addressController = TextEditingController(
      text: widget.existing?.address ?? '',
    );
    _noteController = TextEditingController(text: widget.existing?.note ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phoneError = PhoneValidator.validateOptional(_phoneController.text);
    if (phoneError != null) {
      setState(() {
        _saving = false;
        _error = phoneError;
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .saveSupplier(
          id: widget.existing?.id,
          name: _nameController.text,
          phone: _phoneController.text,
          address: _addressController.text,
          note: _noteController.text,
        );
    if (!mounted) return;
    if (res.error != null || res.supplier == null) {
      setState(() {
        _saving = false;
        _error = res.error ?? 'သိမ်းဆည်းမှု မအောင်မြင်ပါ။';
      });
      return;
    }
    Navigator.of(context).pop(res.supplier);
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final isEdit = widget.existing != null;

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
            _PoModalHeader(
              icon: isEdit
                  ? Icons.edit_outlined
                  : Icons.add_business_outlined,
              title: isEdit
                  ? 'Supplier အချက်အလက် ပြင်ဆင်ရန်'
                  : 'Supplier အသစ်ထည့်ရန်',
              subtitle: english
                  ? 'Enter supplier details for purchase orders & payables'
                  : 'အဝယ်အော်ဒါနှင့် ပေးရန်ကျန်စာရင်းအတွက် အချက်အလက်ဖြည့်ပါ',
              onClose: () => Navigator.of(context).pop(),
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
                            key: const Key('supplier_name_field'),
                            controller: _nameController,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: tr('Supplier အမည် *'),
                              prefixIcon: const Icon(
                                Icons.storefront_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('supplier_phone_field'),
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: tr('ဖုန်းနံပါတ်'),
                              hintText: english
                                  ? 'e.g. 09-123456789'
                                  : 'ဥပမာ - 09-123456789',
                              prefixIcon: const Icon(
                                Icons.phone_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('supplier_address_field'),
                            controller: _addressController,
                            decoration: InputDecoration(
                              labelText: tr('လိပ်စာ'),
                              prefixIcon: const Icon(
                                Icons.location_on_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _noteController,
                            decoration: InputDecoration(
                              labelText: tr('မှတ်ချက်'),
                              prefixIcon: const Icon(
                                Icons.notes_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      _PoErrorBanner(message: _error!),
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
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('save_supplier_button'),
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
                    label: Text(_saving ? 'သိမ်းနေသည်...' : 'သိမ်းဆည်းမည်'),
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

class RecordSupplierPaymentDialog extends ConsumerStatefulWidget {
  const RecordSupplierPaymentDialog({
    super.key,
    required this.supplier,
    this.initialOrder,
  });

  final Supplier supplier;
  final PurchaseOrder? initialOrder;

  @override
  ConsumerState<RecordSupplierPaymentDialog> createState() =>
      _RecordSupplierPaymentDialogState();
}

class _RecordSupplierPaymentDialogState
    extends ConsumerState<RecordSupplierPaymentDialog> {
  late final TextEditingController _amountController;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  final _refController = TextEditingController();
  final _noteController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final defaultAmount =
        widget.initialOrder?.balanceDue ?? widget.supplier.payableBalance;
    _amountController = TextEditingController(text: defaultAmount.toString());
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
      setState(() => _error = 'ပေးချေငွေပမာဏ ထည့်သွင်းပါ။');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });

    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .recordSupplierPayment(
          supplierId: widget.supplier.id,
          amount: amount,
          paymentMethod: _paymentMethod,
          purchaseOrderId: widget.initialOrder?.id,
          referenceNo: _refController.text.trim(),
          note: _noteController.text.trim(),
        );
    if (!mounted) return;
    if (res.error != null || res.entry == null) {
      setState(() {
        _submitting = false;
        _error = res.error ?? 'ငွေပေးချေမှု မအောင်မြင်ပါ။';
      });
      return;
    }
    Navigator.of(context).pop(res.entry);
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final currentDue = widget.supplier.payableBalance;
    final poDue = widget.initialOrder?.balanceDue;
    final payNow = int.tryParse(_amountController.text.trim()) ?? 0;
    final remainingAfter = (currentDue - payNow).clamp(0, currentDue);
    final quickFull = poDue ?? currentDue;
    final quickHalf = (quickFull / 2).round();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 700),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.payments_outlined,
              title: 'Supplier ပေးရန်ကျန် (AP) ပေးချေမှု',
              subtitle: widget.initialOrder != null
                  ? '${widget.supplier.name} · ${widget.initialOrder!.poNumber}'
                  : widget.supplier.name,
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Balance overview card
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
                          _PoSummaryChip(
                            label: english ? 'Current AP Due' : 'လက်ရှိ ပေးရန်ကျန်',
                            value: formatMmk(currentDue),
                            valueColor: currentDue > 0
                                ? PosColors.danger
                                : PosColors.success,
                            backgroundColor: currentDue > 0
                                ? PosColors.danger.withValues(alpha: 0.08)
                                : PosColors.success.withValues(alpha: 0.08),
                          ),
                          if (poDue != null)
                            _PoSummaryChip(
                              label: english
                                  ? '${widget.initialOrder!.poNumber} Due'
                                  : '${widget.initialOrder!.poNumber} ကျန်',
                              value: formatMmk(poDue),
                              valueColor: PosColors.warning,
                              backgroundColor: PosColors.warning.withValues(
                                alpha: 0.08,
                              ),
                            ),
                          _PoSummaryChip(
                            label: english ? 'After Payment' : 'ပေးပြီးကျန်မည်',
                            value: formatMmk(remainingAfter),
                            valueColor: remainingAfter > 0
                                ? PosColors.textPrimary
                                : PosColors.success,
                            backgroundColor: remainingAfter == 0
                                ? PosColors.success.withValues(alpha: 0.08)
                                : PosColors.surfaceMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Payment form card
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
                            key: const Key('supplier_payment_amount_field'),
                            controller: _amountController,
                            onChanged: (_) => setState(() => _error = null),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: tr('ပေးချေငွေ (ကျပ်)'),
                              prefixIcon: const Icon(
                                Icons.payments_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          if (quickFull > 0) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.check_circle_outline,
                                    size: 16,
                                    color: PosColors.success,
                                  ),
                                  label: Text(
                                    english
                                        ? 'Pay full (${formatMmk(quickFull)})'
                                        : 'အပြည့်ပေး (${formatMmk(quickFull)})',
                                  ),
                                  onPressed: () {
                                    _amountController.text =
                                        quickFull.toString();
                                    setState(() => _error = null);
                                  },
                                ),
                                if (quickHalf > 0 && quickHalf < quickFull)
                                  ActionChip(
                                    label: Text(
                                      english
                                          ? 'Half (${formatMmk(quickHalf)})'
                                          : 'တစ်ဝက် (${formatMmk(quickHalf)})',
                                    ),
                                    onPressed: () {
                                      _amountController.text =
                                          quickHalf.toString();
                                      setState(() => _error = null);
                                    },
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          _buildPaymentMethodDropdown(
                            value: _paymentMethod,
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _paymentMethod = v);
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _refController,
                            decoration: InputDecoration(
                              labelText: tr('ပြေစာအမှတ်'),
                              prefixIcon: const Icon(
                                Icons.receipt_long_outlined,
                                size: 20,
                              ),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _noteController,
                            decoration: InputDecoration(
                              labelText: tr('မှတ်ချက်'),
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
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      _PoErrorBanner(message: _error!),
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
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('confirm_supplier_payment_button'),
                    onPressed: _submitting ? null : _submit,
                    icon: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline, size: 18),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
                    label: Text(_submitting ? 'သိမ်းနေသည်...' : 'ပေးချေမည်'),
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

class _QuickPackagingUnitDialog extends ConsumerStatefulWidget {
  const _QuickPackagingUnitDialog({required this.product});

  final Product product;

  @override
  ConsumerState<_QuickPackagingUnitDialog> createState() =>
      _QuickPackagingUnitDialogState();
}

class _QuickPackagingUnitDialogState
    extends ConsumerState<_QuickPackagingUnitDialog> {
  static const _unitPresets = ['ဖာ', 'ကတ်', 'ဒါဇင်', 'အိတ်', 'ဘူးကြီး'];
  static const _countPresets = [6, 10, 12, 24, 30, 48];

  late Product _product;
  ProductUnit? _editingUnit;
  bool _changed = false;

  final _unitNameController = TextEditingController(text: 'ဖာ');
  final _conversionController = TextEditingController(text: '24');
  final _sellingPriceController = TextEditingController();
  bool _saving = false;
  String? _error;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _product = widget.product;
  }

  @override
  void dispose() {
    _unitNameController.dispose();
    _conversionController.dispose();
    _sellingPriceController.dispose();
    super.dispose();
  }

  void _startEdit(ProductUnit unit) {
    setState(() {
      _editingUnit = unit;
      _unitNameController.text = unit.unitName;
      _conversionController.text = formatQty(unit.conversionToBase);
      _sellingPriceController.text = unit.retailPrice > 0
          ? unit.retailPrice.toString()
          : '';
      _error = null;
      _statusMessage = null;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingUnit = null;
      _unitNameController.text = 'ဖာ';
      _conversionController.text = '24';
      _sellingPriceController.clear();
      _error = null;
      _statusMessage = null;
    });
  }

  Future<void> _confirmDelete(ProductUnit unit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('ယူနစ်ဖျက်မည်လား?'),
        content: Text(
          '"${unit.unitName}" (1=${formatQty(unit.conversionToBase)} ${_product.baseUnitName}) ယူနစ်ကို ဖျက်လိုက်ပါမည်။',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            child: const Text('ဖျက်မည်'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
      _statusMessage = null;
    });

    final res = await ref
        .read(inventoryNotifierProvider.notifier)
        .deletePackagingUnit(product: _product, unitId: unit.id);

    if (!mounted) return;
    if (res.error != null || res.product == null) {
      setState(() {
        _saving = false;
        _error = res.error ?? 'ယူနစ်ဖျက်မှု မအောင်မြင်ပါ။';
      });
      return;
    }

    setState(() {
      _saving = false;
      _product = res.product!;
      _changed = true;
      if (_editingUnit?.id == unit.id) {
        _editingUnit = null;
        _unitNameController.text = 'ဖာ';
        _conversionController.text = '24';
        _sellingPriceController.clear();
      }
      _statusMessage = '"${unit.unitName}" ယူနစ်ကို ဖျက်ပြီးပါပြီ';
    });
  }

  Future<void> _submit() async {
    final unitName = _unitNameController.text.trim();
    final conv = double.tryParse(_conversionController.text.trim()) ?? 0;
    final priceText = _sellingPriceController.text.trim();
    final price = priceText.isEmpty ? null : int.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price < 0)) {
      setState(() => _error = 'တစ်ဖာလုံး ရောင်းဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
      _statusMessage = null;
    });

    final res = await ref
        .read(inventoryNotifierProvider.notifier)
        .upsertPackagingUnit(
          product: _product,
          editingUnitId: _editingUnit?.id,
          unitName: unitName,
          conversionToBase: conv,
          retailPrice: price,
          wholesalePrice: price,
        );

    if (!mounted) return;
    if (res.error != null || res.product == null || res.unit == null) {
      setState(() {
        _saving = false;
        _error = res.error ?? 'ယူနစ်သိမ်းဆည်းမှု မအောင်မြင်ပါ။';
      });
      return;
    }

    Navigator.of(context).pop((product: res.product!, unit: res.unit!));
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final baseUnit = _product.baseUnitName;
    final secondaryUnits = _product.secondaryUnits;
    final isEditing = _editingUnit != null;
    final unitName = _unitNameController.text.trim().isEmpty
        ? 'ဖာ'
        : _unitNameController.text.trim();
    final conv = double.tryParse(_conversionController.text.trim()) ?? 0;
    final autoRetail = conv > 0
        ? (_product.defaultUnit.retailPrice * conv).round()
        : 0;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.inventory_2_outlined,
              title: english
                  ? '${_product.name} — Manage Units'
                  : '${_product.name} — ယူနစ်စီမံရန်',
              subtitle:
                  'ဖာ/ကတ် အဝယ်ယူနစ်များကို အသစ်ထည့်၊ ပြင်ဆင်၊ ဖျက်နိုင်သည်',
              onClose: () => Navigator.of(context).pop(
                _changed ? (product: _product, unit: null) : null,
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
                    // Existing units list
                    if (secondaryUnits.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              english
                                  ? 'Existing units (${secondaryUnits.length})'
                                  : 'ရှိပြီးသား ယူနစ်များ (${secondaryUnits.length})',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: PosColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...secondaryUnits.map((u) {
                              final selected = _editingUnit?.id == u.id;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? PosColors.primaryLight.withValues(
                                          alpha: 0.45,
                                        )
                                      : PosColors.surface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? PosColors.primary
                                        : PosColors.border,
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
                                            u.unitName,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            english
                                                ? '1=${formatQty(u.conversionToBase)} $baseUnit · Sell: ${formatMmk(u.retailPrice)}'
                                                : '1=${formatQty(u.conversionToBase)} $baseUnit · ရောင်းဈေး: ${formatMmk(u.retailPrice)}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: PosColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      key: Key('edit_pkg_unit_${u.id}'),
                                      visualDensity: VisualDensity.compact,
                                      tooltip: tr('ပြင်ဆင်မည်'),
                                      onPressed: _saving
                                          ? null
                                          : () => _startEdit(u),
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 19,
                                        color: PosColors.primary,
                                      ),
                                    ),
                                    IconButton(
                                      key: Key('delete_pkg_unit_${u.id}'),
                                      visualDensity: VisualDensity.compact,
                                      tooltip: tr('ဖျက်မည်'),
                                      onPressed: _saving
                                          ? null
                                          : () => _confirmDelete(u),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 19,
                                        color: PosColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Add / Edit form card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isEditing
                              ? PosColors.primary.withValues(alpha: 0.45)
                              : PosColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isEditing
                                      ? (english
                                            ? 'Edit "${_editingUnit!.unitName}" unit'
                                            : '"${_editingUnit!.unitName}" ယူနစ် ပြင်ဆင်ရန်')
                                      : 'ယူနစ်အသစ် ထည့်ရန်',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                              if (isEditing)
                                TextButton(
                                  onPressed: _saving ? null : _cancelEdit,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text('အသစ်ထည့်ရန် ပြောင်း'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _unitPresets.map((preset) {
                              final selected =
                                  _unitNameController.text.trim() == preset;
                              return ChoiceChip(
                                label: Text(preset),
                                selected: selected,
                                onSelected: (_) {
                                  setState(() {
                                    _unitNameController.text = preset;
                                    if (preset == 'ဒါဇင်' && !isEditing) {
                                      _conversionController.text = '12';
                                    }
                                    _error = null;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            key: const Key('quick_pkg_unit_name_field'),
                            controller: _unitNameController,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: tr(
                                'အဝယ်/ထုပ်ပိုး ယူနစ်အမည် (ဥပမာ - ဖာ၊ ကတ်)',
                              ),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('quick_pkg_conversion_field'),
                            controller: _conversionController,
                            onChanged: (_) => setState(() => _error = null),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: english
                                  ? '"$baseUnit" inside 1 $unitName'
                                  : '၁ $unitName တွင် ပါဝင်သော "$baseUnit" အရေအတွက်',
                              isDense: true,
                              suffixText: baseUnit,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _countPresets.map((n) {
                              final selected =
                                  _conversionController.text.trim() ==
                                  n.toString();
                              return ActionChip(
                                label: Text('$n $baseUnit'),
                                backgroundColor: selected
                                    ? PosColors.primaryLight
                                    : null,
                                onPressed: () {
                                  setState(() {
                                    _conversionController.text = n.toString();
                                    _error = null;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('quick_pkg_price_field'),
                            controller: _sellingPriceController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Selling price for 1 $unitName (optional)'
                                  : '၁ $unitName လုံး ရောင်းဈေး (ထည့်လိုပါက)',
                              hintText: autoRetail > 0
                                  ? (english
                                        ? 'Auto ${formatMmk(autoRetail)} if blank'
                                        : 'မထည့်ပါက ${formatMmk(autoRetail)}')
                                  : null,
                              isDense: true,
                            ),
                          ),
                          if (conv > 1) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: PosColors.primaryLight.withValues(
                                  alpha: 0.45,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                english
                                    ? 'Rule: 1 $unitName = ${formatQty(conv)} $baseUnit\n'
                                          'Receiving 1 $unitName in a PO adds +${formatQty(conv)} $baseUnit to stock.'
                                    : 'သတ်မှတ်ချက်: ၁ $unitName = ${formatQty(conv)} $baseUnit\n'
                                          'PO မှ ၁ $unitName လက်ခံတိုင်း Stock ထဲသို့ +${formatQty(conv)} $baseUnit တိုးပါမည်။',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.primaryDark,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.success.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PosColors.success.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          _statusMessage!,
                          style: const TextStyle(
                            color: PosColors.success,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      _PoErrorBanner(message: _error!),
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
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(
                            _changed ? (product: _product, unit: null) : null,
                          ),
                    child: Text(_changed ? 'ပြီးပြီ' : 'မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('confirm_quick_pkg_unit_button'),
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isEditing
                                ? Icons.save_outlined
                                : Icons.add_circle_outline_rounded,
                            size: 18,
                          ),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
                    label: Text(
                      _saving
                          ? 'သိမ်းနေသည်...'
                          : isEditing
                          ? 'ပြင်ဆင်သိမ်းဆည်းမည်'
                          : 'သတ်မှတ်မည်',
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


class _SearchableProductPickerDialog extends ConsumerStatefulWidget {
  const _SearchableProductPickerDialog({
    required this.products,
    required this.addedProductIds,
  });

  final List<Product> products;
  final Set<String> addedProductIds;

  @override
  ConsumerState<_SearchableProductPickerDialog> createState() =>
      _SearchableProductPickerDialogState();
}

class _SearchableProductPickerDialogState
    extends ConsumerState<_SearchableProductPickerDialog> {
  final _searchController = TextEditingController();
  bool _lowStockOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final query = _searchController.text.trim().toLowerCase();
    final lowCount = widget.products
        .where((p) => p.stockOnHand <= 0 || p.isLowStock)
        .length;

    final filtered = widget.products.where((p) {
      if (_lowStockOnly && !(p.stockOnHand <= 0 || p.isLowStock)) {
        return false;
      }
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          p.sku.toLowerCase().contains(query) ||
          p.barcodes.any((b) => b.toLowerCase().contains(query));
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.add_shopping_cart_rounded,
              title: english ? 'Select Product' : 'ပစ္စည်းရွေးချယ်ရန်',
              subtitle: english
                  ? 'Search by product name, SKU, or barcode'
                  : 'ပစ္စည်းအမည်၊ SKU သို့မဟုတ် ဘားကုဒ်ဖြင့် ရှာဖွေပါ',
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, color: PosColors.border),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('po_product_search_field'),
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: english
                          ? 'Search name, SKU, or barcode...'
                          : 'အမည်၊ SKU သို့မဟုတ် ဘားကုဒ် ရိုက်ရှာပါ...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close, size: 18),
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: Text(
                          english
                              ? 'All (${widget.products.length})'
                              : 'အားလုံး (${widget.products.length})',
                        ),
                        selected: !_lowStockOnly,
                        onSelected: (_) =>
                            setState(() => _lowStockOnly = false),
                      ),
                      ChoiceChip(
                        avatar: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: _lowStockOnly
                              ? PosColors.danger
                              : PosColors.warning,
                        ),
                        label: Text(
                          english
                              ? 'Low / Out ($lowCount)'
                              : 'Stock နည်း/ကုန် ($lowCount)',
                        ),
                        selected: _lowStockOnly,
                        selectedColor: PosColors.danger.withValues(alpha: 0.12),
                        onSelected: (_) => setState(() => _lowStockOnly = true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: _PurchaseEmptyState(
                          icon: Icons.search_off_rounded,
                          text: english
                              ? 'No matching products found.'
                              : 'ရှာဖွေထားသော ပစ္စည်း မတွေ့ပါ။',
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = filtered[index];
                        final isOut = p.stockOnHand <= 0;
                        final isLow = !isOut && p.isLowStock;
                        final alreadyAdded = widget.addedProductIds.contains(
                          p.id,
                        );
                        final stockColor = isOut
                            ? PosColors.danger
                            : isLow
                            ? PosColors.warning
                            : PosColors.primaryDark;
                        final stockBg = isOut
                            ? PosColors.danger.withValues(alpha: 0.1)
                            : isLow
                            ? PosColors.warning.withValues(alpha: 0.12)
                            : PosColors.primaryLight.withValues(alpha: 0.6);

                        return Material(
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: alreadyAdded
                                  ? PosColors.primary.withValues(alpha: 0.45)
                                  : PosColors.border,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: Key('po_pick_product_${p.sku}'),
                            onTap: () => Navigator.of(context).pop(p),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: alreadyAdded
                                          ? PosColors.primaryLight
                                          : PosColors.surfaceMuted,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      alreadyAdded
                                          ? Icons.check_circle_outline_rounded
                                          : Icons.inventory_2_outlined,
                                      size: 18,
                                      color: alreadyAdded
                                          ? PosColors.primaryDark
                                          : PosColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                p.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: PosColors.textPrimary,
                                                ),
                                              ),
                                            ),
                                            if (alreadyAdded) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: PosColors.primaryLight,
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  english
                                                      ? 'In PO'
                                                      : 'ထည့်ပြီး',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        PosColors.primaryDark,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${p.sku} · ${english ? 'Cost' : 'အရင်း'}: ${formatMmk(p.costPrice)} / ${p.baseUnitName}',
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
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: stockBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${formatQty(p.stockOnHand)} ${p.baseUnitName}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: stockColor,
                                      ),
                                    ),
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
    );
  }
}
