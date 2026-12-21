import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/utils/barcode_generator.dart';
import '../providers/auth_provider.dart';
import '../providers/catalog_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/purchase_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import '../widgets/barcode_label_print_dialog.dart';
import '../widgets/date_filter_bar.dart';
import '../widgets/pin_dialogs.dart';
import '../widgets/purchase_management_view.dart';
import '../widgets/product_photo.dart';

enum InventorySection { stock, purchaseOrders, suppliers }

enum _InventoryFilter { all, lowStock, movements }

class InventoryView extends ConsumerStatefulWidget {
  const InventoryView({
    super.key,
    this.initialSection = InventorySection.stock,
  });

  final InventorySection initialSection;

  @override
  ConsumerState<InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends ConsumerState<InventoryView> {
  bool _loading = false;
  String _search = '';
  _InventoryFilter _filter = _InventoryFilter.all;
  DateFilterSelection _movementDateFilter = const DateFilterSelection.all();
  late InventorySection _section;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    Future.microtask(_load);
  }

  @override
  void didUpdateWidget(covariant InventoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSection != oldWidget.initialSection) {
      _section = widget.initialSection;
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await Future.wait([
        ref.read(inventoryNotifierProvider.notifier).refreshInventory(),
        ref.read(purchaseNotifierProvider.notifier).refreshPurchases(),
      ]);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String msg, {bool isError = false}) {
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

  Future<void> _openAdjustDialog(
    InventoryItem item, {
    required bool canEditCost,
  }) async {
    final result = await showDialog<_AdjustPayload>(
      context: context,
      builder: (_) => _AdjustStockDialog(item: item, canEditCost: canEditCost),
    );
    if (result == null) return;

    final notifier = ref.read(inventoryNotifierProvider.notifier);
    String? err;
    if (result.signedQty != 0) {
      err = await notifier.adjustStock(
        productId: item.productId,
        movementType: result.type,
        qtyChange: result.signedQty,
        note: result.note,
      );
    }
    if (err == null &&
        result.newThreshold != null &&
        result.newThreshold != item.lowStockThreshold) {
      err = await notifier.updateLowStockThreshold(
        productId: item.productId,
        threshold: result.newThreshold!,
      );
    }
    if (err == null &&
        canEditCost &&
        result.newCostPrice != null &&
        result.newCostPrice != item.costPrice) {
      err = await notifier.updateCostPrice(
        productId: item.productId,
        costPrice: result.newCostPrice!,
      );
    }
    if (!mounted) return;
    if (err != null) {
      _showMessage(err, isError: true);
      return;
    }

    final updated = ref
        .read(inventoryNotifierProvider)
        .inventorySnapshot
        ?.items
        .cast<InventoryItem?>()
        .firstWhere((i) => i?.productId == item.productId, orElse: () => null);
    if (updated != null && updated.isLowStock) {
      _showMessage(
        'Stock သတိပေးချက်: ${updated.name} (ကျန် ${formatQty(updated.qtyOnHand)} ${updated.baseUnitName})',
        isError: updated.isOutOfStock,
      );
    } else {
      _showMessage('${item.name} Stock ကို ပြင်ဆင်ပြီးပါပြီ');
    }
  }

  Future<void> _openCreateProductDialog({required bool canEditCost}) async {
    final input = await showDialog<CreateProductInput>(
      context: context,
      builder: (_) => _CreateProductDialog(canEditCost: canEditCost),
    );
    if (input == null) return;

    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .createNewProduct(input);
    if (!mounted) return;
    if (err != null) {
      _showMessage(err, isError: true);
    } else {
      _showMessage(
        input.hasVariantList
            ? 'ပစ္စည်းအသစ် "${input.name}" (${input.variants.length} Variants) ထည့်သွင်းပြီးပါပြီ'
            : 'ပစ္စည်းအသစ် "${input.name}" ထည့်သွင်းပြီးပါပြီ',
      );
    }
  }

  Future<void> _openAddVariantDialog(InventoryItem item) async {
    final products = ref.read(catalogNotifierProvider).products;
    final baseProduct = products.cast<Product?>().firstWhere(
      (p) => p?.id == item.productId,
      orElse: () => null,
    );
    if (baseProduct == null) return;

    final result = await showDialog<_AddVariantResult>(
      context: context,
      builder: (_) => _AddVariantDialog(baseProduct: baseProduct),
    );
    if (result == null) return;

    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .addVariantToProduct(
          baseProduct: baseProduct,
          variant: result.variant,
          baseProductColor: result.baseColor,
          baseProductSize: result.baseSize,
          baseProductFlavor: result.baseFlavor,
        );
    if (!mounted) return;
    if (err != null) {
      _showMessage(err, isError: true);
    } else {
      _showMessage(
        'Variant "${result.variant.summaryLabel}" ထည့်သွင်းပြီးပါပြီ',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(
      inventoryNotifierProvider.select((s) => s.inventorySnapshot),
    );
    final canManage = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canManageCatalogAndStock ?? false,
      ),
    );
    final roleCanViewCost = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canViewCostAndProfit ?? false,
      ),
    );
    final purchaseSummary = ref.watch(
      purchaseNotifierProvider.select(
        (s) => (openPos: s.openPoCount, totalPayable: s.totalPayable),
      ),
    );
    final profitUnlockedBy = ref.watch(
      inventoryNotifierProvider.select((s) => s.profitUnlockedByManagerName),
    );
    final canViewCost = roleCanViewCost || profitUnlockedBy != null;
    final canEditCost = roleCanViewCost;

    final allItems = snapshot?.items ?? const <InventoryItem>[];
    final lowCount = allItems.where((i) => i.isLowStock).length;
    final movements = snapshot?.recentMovements ?? const <StockMovement>[];

    final items = allItems.where((i) {
      if (_filter == _InventoryFilter.lowStock && !i.isLowStock) {
        return false;
      }
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return i.name.toLowerCase().contains(q) ||
          i.sku.toLowerCase().contains(q) ||
          i.barcodes.any((b) => b.toLowerCase().contains(q)) ||
          (i.variant?.summaryLabel.toLowerCase().contains(q) ?? false);
    }).toList();

    final filteredMovements = movements.where((m) {
      if (!_movementDateFilter.matches(m.createdAt)) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return m.productName.toLowerCase().contains(q) ||
          m.sku.toLowerCase().contains(q) ||
          (m.note?.toLowerCase().contains(q) ?? false);
    }).toList();

    return Column(
      children: [
        if (canManage) ...[
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    key: const Key('inv_section_stock'),
                    avatar: const Icon(Icons.inventory_2_outlined, size: 16),
                    label: const Text('Stock စာရင်း'),
                    selected: _section == InventorySection.stock,
                    onSelected: (_) =>
                        setState(() => _section = InventorySection.stock),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('inv_section_po'),
                    avatar: const Icon(Icons.shopping_cart_checkout, size: 16),
                    label: Text(
                      purchaseSummary.openPos > 0
                          ? 'အဝယ်အော်ဒါ (PO • ${purchaseSummary.openPos})'
                          : 'အဝယ်အော်ဒါ (PO)',
                    ),
                    selected: _section == InventorySection.purchaseOrders,
                    onSelected: (_) => setState(
                      () => _section = InventorySection.purchaseOrders,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('inv_section_suppliers'),
                    avatar: const Icon(Icons.local_shipping_outlined, size: 16),
                    label: Text(
                      purchaseSummary.totalPayable > 0
                          ? 'Supplier & AP (${formatMmk(purchaseSummary.totalPayable)})'
                          : 'Supplier & AP',
                    ),
                    selected: _section == InventorySection.suppliers,
                    onSelected: (_) =>
                        setState(() => _section = InventorySection.suppliers),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: PosColors.border),
        ],
        if (_section == InventorySection.purchaseOrders && canManage)
          const Expanded(child: PurchaseOrdersSection())
        else if (_section == InventorySection.suppliers && canManage)
          const Expanded(child: SuppliersSection())
        else ...[
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: const InputDecoration(
                          hintText: 'Stock ရှာဖွေရန် (အမည် / SKU / Barcode / Variant)...',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('batch_barcode_labels_button'),
                      onPressed: () => showBarcodeLabelPrintDialog(context),
                      icon: const Icon(Icons.qr_code_2),
                      label: const Text('Barcode စတစ်ကာ'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    if (canManage)
                      FilledButton.icon(
                        key: const Key('add_product_button'),
                        onPressed: () =>
                            _openCreateProductDialog(canEditCost: canEditCost),
                        icon: const Icon(Icons.add),
                        label: const Text('ပစ္စည်းအသစ်'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      key: const Key('inv_filter_all'),
                      label: Text('အားလုံး (${allItems.length})'),
                      selected: _filter == _InventoryFilter.all,
                      onSelected: (_) =>
                          setState(() => _filter = _InventoryFilter.all),
                    ),
                    ChoiceChip(
                      key: const Key('inv_filter_low'),
                      avatar: Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: lowCount > 0
                            ? PosColors.warning
                            : PosColors.textSecondary,
                      ),
                      label: Text('Stock နည်း/ကုန် ($lowCount)'),
                      selected: _filter == _InventoryFilter.lowStock,
                      onSelected: (_) =>
                          setState(() => _filter = _InventoryFilter.lowStock),
                    ),
                    ChoiceChip(
                      key: const Key('inv_filter_movements'),
                      avatar: const Icon(Icons.history, size: 16),
                      label: Text(
                        'Damage / လှုပ်ရှားမှု (${movements.length})',
                      ),
                      selected: _filter == _InventoryFilter.movements,
                      onSelected: (_) =>
                          setState(() => _filter = _InventoryFilter.movements),
                    ),
                    if (!canViewCost)
                      ActionChip(
                        key: const Key('inventory_unlock_cost_button'),
                        avatar: const Icon(Icons.lock_outline, size: 15),
                        label: const Text('အရင်းဈေးကြည့်ရန် PIN'),
                        onPressed: () async {
                          final approver = await requestManagerApproval(
                            context,
                            ref,
                            actionTitle: 'အရင်းဈေး (Cost Price) ကြည့်ရှုရန်',
                          );
                          if (approver != null) {
                            await ref
                                .read(inventoryNotifierProvider.notifier)
                                .unlockProfitWithManagerPin(approver);
                          }
                        },
                      ),
                  ],
                ),
                if (lowCount > 0 && _filter == _InventoryFilter.all) ...[
                  const SizedBox(height: 10),
                  Container(
                    key: const Key('inventory_low_stock_banner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: PosColors.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: PosColors.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: PosColors.warning,
                          size: 19,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'သတိပေးချက်: ပစ္စည်း $lowCount မျိုး Stock နည်းနေပါသည် (သို့မဟုတ်) ကုန်နေပါသည်။',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.textPrimary,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(
                            () => _filter = _InventoryFilter.lowStock,
                          ),
                          child: const Text('ကြည့်မည်'),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_filter == _InventoryFilter.movements) ...[
                  const SizedBox(height: 10),
                  DateFilterBar(
                    keyPrefix: 'inv_movement_date',
                    value: _movementDateFilter,
                    onChanged: (next) =>
                        setState(() => _movementDateFilter = next),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: PosColors.border),
          if (_loading && snapshot == null)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_filter == _InventoryFilter.movements)
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: filteredMovements.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 60),
                          _InventoryEmptyState(
                            icon: Icons.history,
                            text: 'Stock လှုပ်ရှားမှု / Damage မှတ်တမ်း မရှိသေးပါ။',
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: filteredMovements.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _StockMovementTile(
                          movement: filteredMovements[index],
                        ),
                      ),
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: items.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 60),
                          _InventoryEmptyState(
                            icon: Icons.inventory_2_outlined,
                            text: 'Stock စာရင်း မရှိသေးပါ။',
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(14),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return _StockItemCard(
                            item: item,
                            canManage: canManage,
                            canViewCost: canViewCost,
                            onEditPhoto: () async {
                              final photo = await editProductPhoto(context, item.photoBase64);
                              if (photo == null || !mounted) return;
                              final error = await ref
                                  .read(catalogNotifierProvider.notifier)
                                  .updateProductPhoto(item.productId, photo.isEmpty ? null : photo);
                              if (!mounted) return;
                              if (error == null) await _load();
                              if (mounted) _showMessage(error ?? 'ပစ္စည်းပုံ သိမ်းပြီးပါပြီ', isError: error != null);
                            },
                            onPrintBarcode: () {
                              final products = ref
                                  .read(catalogNotifierProvider)
                                  .products;
                              final product = products
                                  .cast<Product?>()
                                  .firstWhere(
                                    (p) => p?.id == item.productId,
                                    orElse: () => null,
                                  );
                              if (product != null) {
                                showBarcodeLabelPrintDialog(
                                  context,
                                  initialProduct: product,
                                );
                              }
                            },
                            onAddVariant: () => _openAddVariantDialog(item),
                            onAdjust: () => _openAdjustDialog(
                              item,
                              canEditCost: canEditCost,
                            ),
                          );
                        },
                      ),
              ),
            ),
        ],
      ],
    );
  }
}

class _AdjustPayload {
  const _AdjustPayload({
    required this.type,
    required this.signedQty,
    this.note,
    this.newThreshold,
    this.newCostPrice,
  });

  final StockAdjustmentType type;
  final double signedQty;
  final String? note;
  final double? newThreshold;
  final int? newCostPrice;
}

class _AdjustStockDialog extends StatefulWidget {
  const _AdjustStockDialog({required this.item, this.canEditCost = false});

  final InventoryItem item;
  final bool canEditCost;

  @override
  State<_AdjustStockDialog> createState() => _AdjustStockDialogState();
}

class _AdjustStockDialogState extends State<_AdjustStockDialog> {
  StockAdjustmentType _type = StockAdjustmentType.purchaseReceive;
  final _qtyController = TextEditingController(text: '10');
  final _noteController = TextEditingController();
  late final TextEditingController _thresholdController;
  late final TextEditingController _costController;
  String? _error;

  static const _deductionReasons = [
    'ပျက်စီး/ကွဲအက်',
    'ပျောက်ဆုံး',
    'သက်တမ်းကုန် (Expired)',
    'ဆိုင်သုံး',
  ];

  @override
  void initState() {
    super.initState();
    _thresholdController = TextEditingController(
      text: formatQty(widget.item.lowStockThreshold),
    );
    _costController = TextEditingController(
      text: widget.item.costPrice.toString(),
    );
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _noteController.dispose();
    _thresholdController.dispose();
    _costController.dispose();
    super.dispose();
  }

  double get _computedSignedQty {
    final parsed = double.tryParse(_qtyController.text.trim()) ?? 0;
    if (parsed == 0) return 0;
    if (_type.isDeduction) return -parsed.abs();
    if (_type == StockAdjustmentType.purchaseReceive) return parsed.abs();
    return parsed;
  }

  void _submit() {
    final signed = _computedSignedQty;
    final newThreshold = double.tryParse(_thresholdController.text.trim());
    final newCost = widget.canEditCost
        ? int.tryParse(_costController.text.trim())
        : null;
    final thresholdChanged =
        newThreshold != null &&
        newThreshold >= 0 &&
        newThreshold != widget.item.lowStockThreshold;
    final costChanged =
        newCost != null && newCost >= 0 && newCost != widget.item.costPrice;
    if (signed == 0 && !thresholdChanged && !costChanged) {
      setState(() => _error = 'အရေအတွက် ထည့်သွင်းပါ။');
      return;
    }
    if (newThreshold != null && newThreshold < 0) {
      setState(() => _error = 'သတိပေးအဆင့်သည် 0 ထက် မနည်းရပါ။');
      return;
    }
    if (newCost != null && newCost < 0) {
      setState(() => _error = 'အရင်းဈေးသည် 0 ထက် မနည်းရပါ။');
      return;
    }
    Navigator.of(context).pop(
      _AdjustPayload(
        type: _type,
        signedQty: signed,
        note: _noteController.text.trim(),
        newThreshold: newThreshold,
        newCostPrice: newCost,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final signed = _computedSignedQty;
    final nextBalance = widget.item.qtyOnHand + signed;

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
              Text(
                '${widget.item.name} Stock ပြင်ဆင်ရန်',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'လက်ရှိ: ${formatQty(widget.item.qtyOnHand)} ${widget.item.baseUnitName}'
                '${signed != 0 ? ' → အသစ်: ${formatQty(nextBalance)} ${widget.item.baseUnitName}' : ''}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: signed != 0 ? FontWeight.w700 : FontWeight.w400,
                  color: _type.isDeduction
                      ? PosColors.danger
                      : PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: StockAdjustmentType.values.map((t) {
                  final selected = _type == t;
                  return ChoiceChip(
                    key: Key('adjust_type_${t.apiValue}'),
                    label: Text(t.label),
                    selected: selected,
                    selectedColor: t.isDeduction
                        ? PosColors.danger.withValues(alpha: 0.14)
                        : PosColors.primaryLight,
                    onSelected: (_) => setState(() {
                      _type = t;
                      _error = null;
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('adjust_qty_field'),
                controller: _qtyController,
                onChanged: (_) => setState(() => _error = null),
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: _type == StockAdjustmentType.adjustment
                      ? 'အပြောင်းအလဲ အရေအတွက် (+/-)'
                      : _type.isDeduction
                      ? 'နှုတ်မည့် အရေအတွက် (${widget.item.baseUnitName})'
                      : 'အရေအတွက် (${widget.item.baseUnitName})',
                ),
              ),
              if (_type.isDeduction) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _deductionReasons
                      .map(
                        (reason) => ActionChip(
                          label: Text(reason),
                          onPressed: () {
                            _noteController.text = reason;
                            setState(() {});
                          },
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('adjust_note_field'),
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: _type.isDeduction
                      ? 'ပျက်စီး/ပျောက်ဆုံး အကြောင်းအရင်း'
                      : 'မှတ်ချက် (ထည့်လိုပါက)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('adjust_threshold_field'),
                controller: _thresholdController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText:
                      'Stock နည်း သတိပေးအဆင့် (${widget.item.baseUnitName})',
                  prefixIcon: const Icon(Icons.notifications_active_outlined),
                ),
              ),
              if (widget.canEditCost) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('adjust_cost_price_field'),
                  controller: _costController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'အရင်းဈေး (Cost Price - ကျပ်)',
                    prefixIcon: Icon(Icons.price_change_outlined),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton(
                    key: const Key('confirm_adjust_button'),
                    onPressed: _submit,
                    style: _type.isDeduction
                        ? FilledButton.styleFrom(
                            backgroundColor: PosColors.danger,
                          )
                        : null,
                    child: Text(
                      _type.isDeduction ? 'စာရင်းနှုတ်မည်' : 'သိမ်းဆည်းမည်',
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

final ButtonStyle _compactActionStyle = OutlinedButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
);

class _InventoryEmptyState extends StatelessWidget {
  const _InventoryEmptyState({required this.icon, required this.text});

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

class _StockItemCard extends StatelessWidget {
  const _StockItemCard({
    required this.item,
    required this.canManage,
    required this.canViewCost,
    required this.onPrintBarcode,
    required this.onAddVariant,
    required this.onAdjust,
    required this.onEditPhoto,
  });

  final InventoryItem item;
  final bool canManage;
  final bool canViewCost;
  final VoidCallback onPrintBarcode;
  final VoidCallback onAddVariant;
  final VoidCallback onAdjust;
  final VoidCallback onEditPhoto;

  @override
  Widget build(BuildContext context) {
    final out = item.isOutOfStock;
    final low = item.isLowStock;
    final qtyColor = out
        ? PosColors.danger
        : (low ? PosColors.warning : PosColors.primary);
    final hasVariant = item.variant != null && item.variant!.hasAttributes;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: out
              ? PosColors.danger.withValues(alpha: 0.4)
              : (low
                    ? PosColors.warning.withValues(alpha: 0.45)
                    : PosColors.border),
        ),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProductPhoto(photoBase64: item.photoBase64),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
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
                  color: qtyColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: qtyColor,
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
              _InfoPill(icon: Icons.qr_code, text: item.sku),
              if (item.barcodes.isNotEmpty)
                _InfoPill(
                  icon: Icons.qr_code_2,
                  text: item.barcodes.join(', '),
                ),
              if (canViewCost && item.costPrice > 0)
                _InfoPill(
                  icon: Icons.price_change_outlined,
                  text: 'အရင်း: ${formatMmk(item.costPrice)}',
                ),
              _InfoPill(
                icon: Icons.notifications_none_rounded,
                text:
                    'Low-stock သတိပေး: ${formatQty(item.lowStockThreshold)} ${item.baseUnitName}',
              ),
              if (out)
                const _InfoPill(
                  icon: Icons.error_outline,
                  text: 'ကုန်နေသည်',
                  color: PosColors.danger,
                )
              else if (low)
                const _InfoPill(
                  icon: Icons.warning_amber_rounded,
                  text: 'Stock နည်းနေသည်',
                  color: PosColors.warning,
                ),
            ],
          ),
          if (hasVariant) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (item.variant!.color?.isNotEmpty == true)
                  _VariantTag('အရောင်: ${item.variant!.color}'),
                if (item.variant!.size?.isNotEmpty == true)
                  _VariantTag('ဆိုဒ်: ${item.variant!.size}'),
                if (item.variant!.flavor?.isNotEmpty == true)
                  _VariantTag('အရသာ: ${item.variant!.flavor}'),
              ],
            ),
          ],
          if (canManage) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: PosColors.border),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  key: Key('edit_product_photo_${item.sku}'),
                  onPressed: onEditPhoto,
                  icon: const Icon(Icons.photo_outlined, size: 16),
                  label: const Text('ပုံ'),
                  style: _compactActionStyle,
                ),
                OutlinedButton.icon(
                  key: Key('print_barcode_${item.sku}'),
                  onPressed: onPrintBarcode,
                  icon: const Icon(Icons.qr_code_2, size: 16),
                  label: const Text('Barcode'),
                  style: _compactActionStyle,
                ),
                OutlinedButton(
                  key: Key('add_variant_${item.sku}'),
                  onPressed: onAddVariant,
                  style: _compactActionStyle,
                  child: const Text('+ Variant'),
                ),
                OutlinedButton(
                  key: Key('adjust_stock_${item.sku}'),
                  onPressed: onAdjust,
                  style: _compactActionStyle,
                  child: const Text('ညှိမည်'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StockMovementTile extends StatelessWidget {
  const _StockMovementTile({required this.movement});

  final StockMovement movement;

  @override
  Widget build(BuildContext context) {
    final isNeg = movement.qtyChange < 0;
    final color = isNeg ? PosColors.danger : PosColors.success;
    final sign = movement.qtyChange > 0 ? '+' : '';
    final typeLabel = switch (movement.movementType) {
      'PURCHASE_RECEIVE' => 'ကုန်အဝင်',
      'ADJUSTMENT' => 'ညှိနှိုင်း',
      'DAMAGE' => 'ပျက်စီး (Damage)',
      'LOSS' => 'ပျောက်ဆုံး (Loss)',
      'SALE' => 'အရောင်း',
      'VOID_RESTORE' => 'Void ပြန်ထည့်',
      'REFUND_RETURN' => 'Refund ပြန်ဝင်',
      _ => movement.movementType,
    };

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
                  typeLabel,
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
                  formatDateTime(movement.createdAt),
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
            movement.productName,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: PosColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${movement.sku} • ${movement.createdBy}'
            '${movement.note != null ? ' • ${movement.note}' : ''}',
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
                  'ကျန် ${formatQty(movement.balanceAfter)} ${movement.baseUnitName}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              Text(
                '$sign${formatQty(movement.qtyChange)} ${movement.baseUnitName}',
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

class _VariantRowControllers {
  _VariantRowControllers({String initialRetail = '', String initialStock = '0'})
    : color = TextEditingController(),
      size = TextEditingController(),
      flavor = TextEditingController(),
      sku = TextEditingController(),
      barcode = TextEditingController(),
      retail = TextEditingController(text: initialRetail),
      wholesale = TextEditingController(),
      stock = TextEditingController(text: initialStock);

  final TextEditingController color;
  final TextEditingController size;
  final TextEditingController flavor;
  final TextEditingController sku;
  final TextEditingController barcode;
  final TextEditingController retail;
  final TextEditingController wholesale;
  final TextEditingController stock;

  void dispose() {
    color.dispose();
    size.dispose();
    flavor.dispose();
    sku.dispose();
    barcode.dispose();
    retail.dispose();
    wholesale.dispose();
    stock.dispose();
  }
}

class _CreateProductDialog extends ConsumerStatefulWidget {
  const _CreateProductDialog({this.canEditCost = false});

  final bool canEditCost;

  @override
  ConsumerState<_CreateProductDialog> createState() =>
      _CreateProductDialogState();
}

class _CreateProductDialogState extends ConsumerState<_CreateProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _skuController = TextEditingController();
  final _nameController = TextEditingController();
  final Set<String> _extraUnits = {};
  String _unitName = 'ခု';
  final _retailController = TextEditingController();
  final _wholesaleController = TextEditingController();
  final _costController = TextEditingController(text: '0');
  final _barcodeController = TextEditingController();
  final _stockController = TextEditingController(text: '0');
  String? _categoryId;
  String? _photoBase64;
  bool _hasVariants = false;
  final List<_VariantRowControllers> _variantRows = [];
  String? _variantError;

  @override
  void dispose() {
    _skuController.dispose();
    _nameController.dispose();
    _retailController.dispose();
    _wholesaleController.dispose();
    _costController.dispose();
    _barcodeController.dispose();
    _stockController.dispose();
    for (final row in _variantRows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _createUnit() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameInputDialog(
        title: 'ယူနစ်အသစ် ဖန်တီးရန်',
        label: 'ယူနစ်အမည် (ဥပမာ - ဘူး၊ ထုပ်၊ ခု)',
        fieldKey: Key('new_unit_name_field'),
        confirmKey: Key('confirm_new_unit_button'),
      ),
    );
    if (name == null || !mounted) return;
    setState(() {
      _extraUnits.add(name);
      _unitName = name;
    });
  }

  Future<void> _createCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameInputDialog(
        title: 'အမျိုးအစားအသစ် ဖန်တီးရန်',
        label: 'အမျိုးအစားအမည် (ဥပမာ - အချိုရည်၊ မုန့်)',
        fieldKey: Key('new_category_name_field'),
        confirmKey: Key('confirm_new_category_button'),
      ),
    );
    if (name == null || !mounted) return;
    final result = await ref
        .read(catalogNotifierProvider.notifier)
        .createCategory(name);
    if (!mounted) return;
    if (result.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.error!)));
      return;
    }
    setState(() => _categoryId = result.category!.id);
  }

  void _toggleVariants(bool enabled) {
    setState(() {
      _hasVariants = enabled;
      _variantError = null;
      if (enabled && _variantRows.isEmpty) {
        _variantRows.add(
          _VariantRowControllers(initialRetail: _retailController.text.trim()),
        );
        _variantRows.add(
          _VariantRowControllers(initialRetail: _retailController.text.trim()),
        );
      }
    });
  }

  void _addVariantRow() {
    setState(() {
      _variantRows.add(
        _VariantRowControllers(initialRetail: _retailController.text.trim()),
      );
    });
  }

  void _removeVariantRow(int index) {
    if (_variantRows.length <= 1) return;
    setState(() {
      final removed = _variantRows.removeAt(index);
      removed.dispose();
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_hasVariants) {
      final drafts = <ProductVariantDraft>[];
      for (var i = 0; i < _variantRows.length; i++) {
        final r = _variantRows[i];
        final draft = ProductVariantDraft(
          sku: r.sku.text.trim(),
          barcode: r.barcode.text.trim(),
          color: r.color.text.trim(),
          size: r.size.text.trim(),
          flavor: r.flavor.text.trim(),
          retailPrice: int.tryParse(r.retail.text.trim()) ?? -1,
          wholesalePrice: int.tryParse(r.wholesale.text.trim()),
          initialStock: double.tryParse(r.stock.text.trim()) ?? 0,
        );
        if (!draft.hasAttributes) {
          setState(
            () => _variantError =
                'Variant #${i + 1} အတွက် Color၊ Size သို့မဟုတ် Flavor အနည်းဆုံး ၁ ခု ထည့်ပါ။',
          );
          return;
        }
        if (draft.retailPrice < 0) {
          setState(
            () => _variantError =
                'Variant #${i + 1} အတွက် လက်လီဈေး မှန်ကန်စွာ ထည့်ပါ။',
          );
          return;
        }
        drafts.add(draft);
      }

      Navigator.of(context).pop(
        CreateProductInput(
          name: _nameController.text.trim(),
          photoBase64: _photoBase64,
          baseUnitName: _unitName,
          retailPrice: drafts.first.retailPrice,
          categoryId: _categoryId,
          variants: drafts,
        ),
      );
      return;
    }

    final retail = int.tryParse(_retailController.text.trim()) ?? 0;
    final wholesale = int.tryParse(_wholesaleController.text.trim());
    final cost = widget.canEditCost
        ? (int.tryParse(_costController.text.trim()) ?? 0)
        : 0;
    final stock = double.tryParse(_stockController.text.trim()) ?? 0;

    Navigator.of(context).pop(
      CreateProductInput(
        sku: _skuController.text.trim(),
        photoBase64: _photoBase64,
        name: _nameController.text.trim(),
        baseUnitName: _unitName,
        retailPrice: retail,
        wholesalePrice: wholesale,
        costPrice: cost,
        categoryId: _categoryId,
        barcode: _barcodeController.text.trim(),
        initialStock: stock,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogNotifierProvider);
    final categories = catalog.categories;
    final unitOptions = <String>{
      'ခု',
      ...catalog.products
          .map((p) => p.baseUnitName.trim())
          .where((u) => u.isNotEmpty),
      ..._extraUnits,
      _unitName,
    }.toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _hasVariants ? 560 : 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'ပစ္စည်းအသစ် ထည့်သွင်းရန်',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    ProductPhoto(photoBase64: _photoBase64, size: 64),
                    const SizedBox(width: 12),
                    TextButton.icon(
                      onPressed: () async {
                        final photo = await editProductPhoto(context, _photoBase64);
                        if (mounted && photo != null) {
                          setState(() => _photoBase64 = photo.isEmpty ? null : photo);
                        }
                      },
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('ပစ္စည်းပုံ ရွေးမည်'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('create_product_name_field'),
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'ပစ္စည်းအမည် *'),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'အမည်ထည့်ပါ' : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('unit_$_unitName'),
                        initialValue: _unitName,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'အခြေခံယူနစ် *',
                        ),
                        items: unitOptions
                            .map(
                              (u) => DropdownMenuItem(
                                value: u,
                                child: Text(u, overflow: TextOverflow.ellipsis),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _unitName = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const Key('create_unit_button'),
                      onPressed: _createUnit,
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('အသစ်'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!_hasVariants) ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('create_product_stock_field'),
                    controller: _stockController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'ကနဦး Stock'),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'cat_${_categoryId}_${categories.length}',
                        ),
                        initialValue: _categoryId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'အမျိုးအစား',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text(
                              'မရွေးပါ',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...categories.map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(
                                c.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) => setState(() => _categoryId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const Key('create_category_button'),
                      onPressed: _createCategory,
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('အသစ်'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  key: const Key('toggle_variants_mode'),
                  contentPadding: EdgeInsets.zero,
                  value: _hasVariants,
                  onChanged: _toggleVariants,
                  title: const Text(
                    'Variant များခွဲမည် (Color / Size / Flavor)',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'အရောင်၊ ဆိုဒ်၊ အရသာတစ်ခုချင်းစီအတွက် Barcode/SKU သီးသန့်သတ်မှတ်ရန်',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
                if (!_hasVariants) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('create_product_retail_field'),
                          controller: _retailController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'လက်လီဈေး (ကျပ်) *',
                          ),
                          validator: (v) {
                            final val = int.tryParse(v?.trim() ?? '');
                            if (val == null || val < 0) return 'ဈေးမှန်ထည့်ပါ';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          key: const Key('create_product_wholesale_field'),
                          controller: _wholesaleController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'လက်ကားဈေး',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.canEditCost) ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      key: const Key('create_product_cost_field'),
                      controller: _costController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'အရင်းဈေး (Cost Price - ကျပ်)',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('create_product_barcode_field'),
                          controller: _barcodeController,
                          decoration: InputDecoration(
                            labelText: 'ဘားကုဒ်',
                            suffixIcon: IconButton(
                              tooltip: 'EAN-13 Barcode ထုတ်ရန်',
                              icon: const Icon(Icons.auto_awesome, size: 18),
                              onPressed: () {
                                final seq =
                                    DateTime.now().millisecondsSinceEpoch %
                                    1000000000;
                                _barcodeController.text =
                                    BarcodeEncoder.generateInternalEan13(seq);
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          key: const Key('create_product_sku_field'),
                          controller: _skuController,
                          decoration: const InputDecoration(
                            labelText: 'SKU (မထည့်လည်းရ)',
                            hintText: 'အလိုအလျောက်ထုတ်မည်',
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  ...List.generate(_variantRows.length, (i) {
                    final r = _variantRows[i];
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
                            children: [
                              Text(
                                'Variant #${i + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: PosColors.primary,
                                ),
                              ),
                              const Spacer(),
                              if (_variantRows.length > 1)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: PosColors.danger,
                                  ),
                                  onPressed: () => _removeVariantRow(i),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: Key('variant_color_field_$i'),
                                  controller: r.color,
                                  decoration: const InputDecoration(
                                    labelText: 'အရောင် (Color)',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_size_field_$i'),
                                  controller: r.size,
                                  decoration: const InputDecoration(
                                    labelText: 'ဆိုဒ် (Size)',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_flavor_field_$i'),
                                  controller: r.flavor,
                                  decoration: const InputDecoration(
                                    labelText: 'အရသာ (Flavor)',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: Key('variant_barcode_field_$i'),
                                  controller: r.barcode,
                                  decoration: const InputDecoration(
                                    labelText: 'Barcode *',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_sku_field_$i'),
                                  controller: r.sku,
                                  decoration: const InputDecoration(
                                    labelText: 'SKU (Auto)',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: Key('variant_retail_field_$i'),
                                  controller: r.retail,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'လက်လီဈေး *',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_wholesale_field_$i'),
                                  controller: r.wholesale,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'လက်ကားဈေး',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_stock_field_$i'),
                                  controller: r.stock,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Stock',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const Key('add_variant_row_button'),
                      onPressed: _addVariantRow,
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('Variant ထပ်ထည့်မည်'),
                    ),
                  ),
                  if (_variantError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _variantError!,
                      style: const TextStyle(
                        color: PosColors.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('မလုပ်တော့ပါ'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('create_product_submit_button'),
                      onPressed: _submit,
                      child: const Text('သိမ်းဆည်းမည်'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddVariantResult {
  const _AddVariantResult({
    required this.variant,
    this.baseColor,
    this.baseSize,
    this.baseFlavor,
  });

  final ProductVariantDraft variant;
  final String? baseColor;
  final String? baseSize;
  final String? baseFlavor;
}

class _AddVariantDialog extends StatefulWidget {
  const _AddVariantDialog({required this.baseProduct});
  final Product baseProduct;

  @override
  State<_AddVariantDialog> createState() => _AddVariantDialogState();
}

class _AddVariantDialogState extends State<_AddVariantDialog> {
  final _baseColorController = TextEditingController();
  final _baseSizeController = TextEditingController();
  final _baseFlavorController = TextEditingController();
  final _colorController = TextEditingController();
  final _sizeController = TextEditingController();
  final _flavorController = TextEditingController();
  final _skuController = TextEditingController();
  final _barcodeController = TextEditingController();
  late final TextEditingController _retailController;
  late final TextEditingController _wholesaleController;
  final _stockController = TextEditingController(text: '0');
  String? _error;

  @override
  void initState() {
    super.initState();
    _retailController = TextEditingController(
      text: widget.baseProduct.defaultUnit.retailPrice.toString(),
    );
    _wholesaleController = TextEditingController(
      text: widget.baseProduct.defaultUnit.wholesalePrice.toString(),
    );
  }

  @override
  void dispose() {
    _baseColorController.dispose();
    _baseSizeController.dispose();
    _baseFlavorController.dispose();
    _colorController.dispose();
    _sizeController.dispose();
    _flavorController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _retailController.dispose();
    _wholesaleController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  void _submit() {
    final draft = ProductVariantDraft(
      sku: _skuController.text.trim(),
      barcode: _barcodeController.text.trim(),
      color: _colorController.text.trim(),
      size: _sizeController.text.trim(),
      flavor: _flavorController.text.trim(),
      retailPrice: int.tryParse(_retailController.text.trim()) ?? -1,
      wholesalePrice: int.tryParse(_wholesaleController.text.trim()),
      initialStock: double.tryParse(_stockController.text.trim()) ?? 0,
    );
    if (!draft.hasAttributes) {
      setState(
        () =>
            _error = 'အရောင်၊ ဆိုဒ် သို့မဟုတ် အရသာ အနည်းဆုံး ၁ ခု ထည့်သွင်းပါ။',
      );
      return;
    }
    if (draft.retailPrice < 0) {
      setState(() => _error = 'မှန်ကန်သော လက်လီဈေး ထည့်သွင်းပါ။');
      return;
    }
    Navigator.of(context).pop(
      _AddVariantResult(
        variant: draft,
        baseColor: _baseColorController.text.trim(),
        baseSize: _baseSizeController.text.trim(),
        baseFlavor: _baseFlavorController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final needsBaseMeta = widget.baseProduct.variant == null;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.baseProduct.displayGroupName} - Variant အသစ်ထည့်ရန်',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (needsBaseMeta) ...[
                const SizedBox(height: 10),
                const Text(
                  'မူရင်းပစ္စည်းအတွက် Variant အချက်အလက် (ထည့်လိုပါက)',
                  style: TextStyle(
                    fontSize: 12,
                    color: PosColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _baseColorController,
                        decoration: const InputDecoration(
                          labelText: 'မူရင်း Color',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseSizeController,
                        decoration: const InputDecoration(
                          labelText: 'မူရင်း Size',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseFlavorController,
                        decoration: const InputDecoration(
                          labelText: 'မူရင်း Flavor',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Variant အသစ် အချက်အလက်',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_color_field'),
                      controller: _colorController,
                      decoration: const InputDecoration(
                        labelText: 'အရောင် (Color)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_size_field'),
                      controller: _sizeController,
                      decoration: const InputDecoration(
                        labelText: 'ဆိုဒ် (Size)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_flavor_field'),
                      controller: _flavorController,
                      decoration: const InputDecoration(
                        labelText: 'အရသာ (Flavor)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_barcode_field'),
                      controller: _barcodeController,
                      decoration: const InputDecoration(labelText: 'Barcode *'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_sku_field'),
                      controller: _skuController,
                      decoration: const InputDecoration(
                        labelText: 'SKU (Auto)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_retail_field'),
                      controller: _retailController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'လက်လီဈေး *',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_wholesale_field'),
                      controller: _wholesaleController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'လက်ကားဈေး'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_stock_field'),
                      controller: _stockController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'ကနဦး Stock',
                      ),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('confirm_add_variant_button'),
                    onPressed: _submit,
                    child: const Text('သိမ်းဆည်းမည်'),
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

class _NameInputDialog extends StatefulWidget {
  const _NameInputDialog({
    required this.title,
    required this.label,
    required this.fieldKey,
    required this.confirmKey,
  });

  final String title;
  final String label;
  final Key fieldKey;
  final Key confirmKey;

  @override
  State<_NameInputDialog> createState() => _NameInputDialogState();
}

class _NameInputDialogState extends State<_NameInputDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'အမည် ထည့်ပါ။');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        key: widget.fieldKey,
        controller: _controller,
        autofocus: true,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(labelText: widget.label, errorText: _error),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('ပယ်ဖျက်'),
        ),
        FilledButton(
          key: widget.confirmKey,
          onPressed: _submit,
          child: const Text('ဖန်တီးမည်'),
        ),
      ],
    );
  }
}

class _VariantTag extends StatelessWidget {
  const _VariantTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PosColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: PosColors.textPrimary,
        ),
      ),
    );
  }
}
