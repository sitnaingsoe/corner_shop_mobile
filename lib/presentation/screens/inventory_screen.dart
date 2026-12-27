import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/audit_entities.dart';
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
import '../widgets/pos_ui_kit.dart';
import '../widgets/pin_dialogs.dart';
import '../widgets/product_import_dialog.dart';
import '../widgets/purchase_management_view.dart';
import '../widgets/product_photo.dart';

enum InventorySection { stock, purchaseOrders, suppliers }

enum PurchaseSection { purchaseOrders, suppliers }

class _SectionPillTab extends StatelessWidget {
  const _SectionPillTab({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? PosColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected ? PosShadows.primaryGlow : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : PosColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? Colors.white : PosColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PurchaseView extends ConsumerStatefulWidget {
  const PurchaseView({
    super.key,
    this.initialSection = PurchaseSection.purchaseOrders,
  });

  final PurchaseSection initialSection;

  @override
  ConsumerState<PurchaseView> createState() => _PurchaseViewState();
}

class _PurchaseViewState extends ConsumerState<PurchaseView> {
  bool _loading = false;
  late PurchaseSection _section;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    Future.microtask(_load);
  }

  @override
  void didUpdateWidget(covariant PurchaseView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSection != oldWidget.initialSection) {
      _section = widget.initialSection;
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await ref.read(purchaseNotifierProvider.notifier).refreshPurchases();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          alignment: Alignment.centerLeft,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: PosColors.surfaceMuted,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: PosColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SectionPillTab(
                    key: const Key('inv_section_po'),
                    icon: Icons.shopping_cart_checkout_rounded,
                    label: english ? 'Purchase Orders' : 'အဝယ်အော်ဒါ (PO)',
                    selected: _section == PurchaseSection.purchaseOrders,
                    onTap: () => setState(
                      () => _section = PurchaseSection.purchaseOrders,
                    ),
                  ),
                  const SizedBox(width: 4),
                  _SectionPillTab(
                    key: const Key('inv_section_suppliers'),
                    icon: Icons.storefront_outlined,
                    label: english ? 'Suppliers' : 'Supplier',
                    selected: _section == PurchaseSection.suppliers,
                    onTap: () => setState(
                      () => _section = PurchaseSection.suppliers,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        if (_loading)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else
          Expanded(
            child: _section == PurchaseSection.purchaseOrders
                ? const PurchaseOrdersSection()
                : const SuppliersSection(),
          ),
      ],
    );
  }
}

typedef StockView = InventoryView;
typedef StockScreen = InventoryView;
typedef PurchaseManagementView = PurchaseView;
typedef PurchaseScreen = PurchaseView;
typedef SupplierPurchaseView = PurchaseView;

enum _InventoryFilter { all, lowStock, movements, archived }

enum _StockViewMode { compact, detailed }

class InventoryView extends ConsumerStatefulWidget {
  const InventoryView({
    super.key,
    this.initialSection = InventorySection.stock,
    this.showSections = true,
  });

  final InventorySection initialSection;
  final bool showSections;

  @override
  ConsumerState<InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends ConsumerState<InventoryView> {
  bool _loading = false;
  String _search = '';
  _InventoryFilter _filter = _InventoryFilter.all;
  _StockViewMode _viewMode = _StockViewMode.compact;
  final Set<String> _expandedProductIds = <String>{};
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
    final english = ref.read(appLanguageProvider) == AppLanguage.en;
    if (updated != null && updated.isLowStock) {
      _showMessage(
        english
            ? 'Stock alert: ${updated.name} (left ${formatQty(updated.qtyOnHand)} ${updated.baseUnitName})'
            : 'Stock သတိပေးချက်: ${updated.name} (ကျန် ${formatQty(updated.qtyOnHand)} ${updated.baseUnitName})',
        isError: updated.isOutOfStock,
      );
    } else {
      _showMessage(
        english
            ? '${item.name} stock updated'
            : '${item.name} Stock ကို ပြင်ဆင်ပြီးပါပြီ',
      );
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
      final english = ref.read(appLanguageProvider) == AppLanguage.en;
      _showMessage(
        input.hasVariantList
            ? (english
                  ? 'New product "${input.name}" (${input.variants.length} variants) added'
                  : 'ပစ္စည်းအသစ် "${input.name}" (${input.variants.length} Variants) ထည့်သွင်းပြီးပါပြီ')
            : (english
                  ? 'New product "${input.name}" added'
                  : 'ပစ္စည်းအသစ် "${input.name}" ထည့်သွင်းပြီးပါပြီ'),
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
      final english = ref.read(appLanguageProvider) == AppLanguage.en;
      _showMessage(
        english
            ? 'Variant "${result.variant.summaryLabel}" added'
            : 'Variant "${result.variant.summaryLabel}" ထည့်သွင်းပြီးပါပြီ',
      );
    }
  }

  Future<void> _openEditProductDialog(
    InventoryItem item, {
    required bool canEditCost,
  }) async {
    final products = ref.read(catalogNotifierProvider).products;
    final product = products.cast<Product?>().firstWhere(
      (p) => p?.id == item.productId,
      orElse: () => null,
    );
    if (product == null) return;

    final input = await showDialog<UpdateProductInput>(
      context: context,
      builder: (_) =>
          _EditProductDialog(product: product, canEditCost: canEditCost),
    );
    if (input == null) return;

    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .updateProduct(input);
    if (!mounted) return;
    if (err != null) {
      _showMessage(err, isError: true);
    } else {
      final english = ref.read(appLanguageProvider) == AppLanguage.en;
      _showMessage(
        english
            ? 'Updated "${input.name}"'
            : '"${input.name}" အချက်အလက်ကို ပြင်ဆင်ပြီးပါပြီ',
      );
    }
  }

  Future<void> _openProductLogDialog(InventoryItem item) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ProductLogDialog(item: item),
    );
  }

  Future<void> _archiveProduct(InventoryItem item) async {
    final english = ref.read(appLanguageProvider) == AppLanguage.en;
    final approver = await requestManagerApproval(
      context,
      ref,
      actionTitle: english ? 'Archive product' : 'ပစ္စည်း Archive လုပ်ရန်',
    );
    if (approver == null || !mounted) return;
    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .setProductArchived(
          productId: item.productId,
          productName: item.name,
          productSku: item.sku,
          archived: true,
          approver: approver,
        );
    if (!mounted) return;
    _showMessage(
      err ??
          (english
              ? '${item.name} archived and hidden from POS search.'
              : '${item.name} ကို Archive လုပ်ပြီး POS ရှာဖွေမှုမှ ဖျောက်ထားပါပြီ။'),
      isError: err != null,
    );
  }

  Future<void> _restoreProduct(InventoryItem item) async {
    final english = ref.read(appLanguageProvider) == AppLanguage.en;
    final approver = await requestManagerApproval(
      context,
      ref,
      actionTitle: english ? 'Restore product' : 'ပစ္စည်း ပြန်ဖွင့်ရန်',
    );
    if (approver == null || !mounted) return;
    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .setProductArchived(
          productId: item.productId,
          productName: item.name,
          productSku: item.sku,
          archived: false,
          approver: approver,
        );
    if (!mounted) return;
    _showMessage(
      err ??
          (english
              ? '${item.name} restored.'
              : '${item.name} ကို ပြန်ဖွင့်ပြီးပါပြီ။'),
      isError: err != null,
    );
  }

  Future<void> _deleteProductPermanently(InventoryItem item) async {
    final english = ref.read(appLanguageProvider) == AppLanguage.en;
    if (item.qtyOnHand != 0) {
      _showMessage(
        english
            ? 'Stock is not zero. Adjust stock to 0 before deleting.'
            : 'Stock ကျန်နေသေးသဖြင့် အပြီးမဖျက်နိုင်ပါ။ Stock ကို 0 ဖြစ်အောင် အရင်ညှိပါ။',
        isError: true,
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(english ? 'Delete permanently?' : 'အပြီးဖျက်မည်လား?'),
        content: Text(
          english
              ? '"${item.name}" will be removed forever. This cannot be undone.'
              : '"${item.name}" ကို အပြီးတိုင်ဖျက်မည်ဖြစ်သည်။ ပြန်ရနိုင်မည်မဟုတ်ပါ။',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(english ? 'Cancel' : 'မလုပ်တော့'),
          ),
          FilledButton(
            key: const Key('confirm_delete_product_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            child: Text(english ? 'Delete' : 'ဖျက်မည်'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final approver = await requestManagerApproval(
      context,
      ref,
      actionTitle: english ? 'Delete product permanently' : 'ပစ္စည်း အပြီးဖျက်ရန်',
    );
    if (approver == null || !mounted) return;
    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .deleteProductPermanently(
          productId: item.productId,
          productName: item.name,
          productSku: item.sku,
          approver: approver,
        );
    if (!mounted) return;
    _showMessage(
      err ??
          (english
              ? '${item.name} deleted.'
              : '${item.name} ကို အပြီးဖျက်ပြီးပါပြီ။'),
      isError: err != null,
    );
  }

  void _toggleExpanded(String productId) {
    setState(() {
      if (!_expandedProductIds.add(productId)) {
        _expandedProductIds.remove(productId);
      }
    });
  }

  Future<void> _editProductPhoto(InventoryItem item) async {
    final photo = await editProductPhoto(context, item.photoBase64);
    if (photo == null || !mounted) return;
    final error = await ref
        .read(catalogNotifierProvider.notifier)
        .updateProductPhoto(item.productId, photo.isEmpty ? null : photo);
    if (!mounted) return;
    if (error == null) await _load();
    if (mounted) {
      _showMessage(
        error ?? 'ပစ္စည်းပုံ သိမ်းပြီးပါပြီ',
        isError: error != null,
      );
    }
  }

  void _printProductBarcode(InventoryItem item) {
    final products = ref.read(catalogNotifierProvider).products;
    final product = products.cast<Product?>().firstWhere(
      (p) => p?.id == item.productId,
      orElse: () => null,
    );
    if (product != null) {
      showBarcodeLabelPrintDialog(context, initialProduct: product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(
      inventoryNotifierProvider.select((s) => s.inventorySnapshot),
    );
    final productsById = {
      for (final p in ref.watch(
        catalogNotifierProvider.select((c) => c.products),
      ))
        p.id: p,
    };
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
    final profitUnlockedBy = ref.watch(
      inventoryNotifierProvider.select((s) => s.profitUnlockedByManagerName),
    );
    final canViewCost = roleCanViewCost || profitUnlockedBy != null;
    final canEditCost = roleCanViewCost;
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;

    final allItems = snapshot?.items ?? const <InventoryItem>[];
    final activeCount = allItems.where((i) => !i.isArchived).length;
    final archivedCount = allItems.where((i) => i.isArchived).length;
    final lowCount = allItems.where((i) => i.isLowStock).length;
    final movements = snapshot?.recentMovements ?? const <StockMovement>[];

    if (_section != InventorySection.stock) {
      return Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: PosColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: PosColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SectionPillTab(
                      key: const Key('inv_section_stock'),
                      icon: Icons.inventory_2_outlined,
                      label: english ? 'Stock' : 'Stock စာရင်း',
                      selected: _section == InventorySection.stock,
                      onTap: () =>
                          setState(() => _section = InventorySection.stock),
                    ),
                    const SizedBox(width: 4),
                    _SectionPillTab(
                      key: const Key('inv_section_po'),
                      icon: Icons.shopping_cart_checkout_rounded,
                      label: english ? 'Purchase Orders' : 'အဝယ်အော်ဒါ (PO)',
                      selected: _section == InventorySection.purchaseOrders,
                      onTap: () => setState(
                        () => _section = InventorySection.purchaseOrders,
                      ),
                    ),
                    const SizedBox(width: 4),
                    _SectionPillTab(
                      key: const Key('inv_section_suppliers'),
                      icon: Icons.storefront_outlined,
                      label: english ? 'Suppliers' : 'Supplier',
                      selected: _section == InventorySection.suppliers,
                      onTap: () => setState(
                        () => _section = InventorySection.suppliers,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: PosColors.border),
          Expanded(
            child: _section == InventorySection.purchaseOrders
                ? const PurchaseOrdersSection()
                : const SuppliersSection(),
          ),
        ],
      );
    }

    final items = allItems.where((i) {
      if (_filter == _InventoryFilter.archived) {
        if (!i.isArchived) return false;
      } else if (i.isArchived) {
        return false;
      }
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
        if (widget.showSections) ...[
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: PosColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: PosColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SectionPillTab(
                      key: const Key('inv_section_stock'),
                      icon: Icons.inventory_2_outlined,
                      label: english ? 'Stock' : 'Stock စာရင်း',
                      selected: _section == InventorySection.stock,
                      onTap: () =>
                          setState(() => _section = InventorySection.stock),
                    ),
                    const SizedBox(width: 4),
                    _SectionPillTab(
                      key: const Key('inv_section_po'),
                      icon: Icons.shopping_cart_checkout_rounded,
                      label: english ? 'Purchase Orders' : 'အဝယ်အော်ဒါ (PO)',
                      selected: _section == InventorySection.purchaseOrders,
                      onTap: () => setState(
                        () => _section = InventorySection.purchaseOrders,
                      ),
                    ),
                    const SizedBox(width: 4),
                    _SectionPillTab(
                      key: const Key('inv_section_suppliers'),
                      icon: Icons.storefront_outlined,
                      label: english ? 'Suppliers' : 'Supplier',
                      selected: _section == InventorySection.suppliers,
                      onTap: () => setState(
                        () => _section = InventorySection.suppliers,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: PosColors.border),
        ],
        ...[
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PosPageHeader(
                  icon: Icons.inventory_2_outlined,
                  title: english ? 'Products & Stock' : 'ကုန်ပစ္စည်းစာရင်း',
                  subtitle: english
                      ? '$activeCount active products · $lowCount low stock'
                      : 'ပစ္စည်း $activeCount မျိုး · လက်ကျန်နည်း $lowCount မျိုး',
                  trailing: _filter != _InventoryFilter.movements
                      ? _StockViewModeToggle(
                          mode: _viewMode,
                          english: english,
                          onChanged: (next) => setState(() => _viewMode = next),
                        )
                      : null,
                ),
                const SizedBox(height: 10),
                PosKpiStrip(
                  tiles: [
                    PosKpiTile(
                      icon: Icons.inventory_2_outlined,
                      label: english ? 'Active' : 'ပစ္စည်းစုစုပေါင်း',
                      value: '$activeCount',
                      onTap: () =>
                          setState(() => _filter = _InventoryFilter.all),
                    ),
                    PosKpiTile(
                      icon: Icons.warning_amber_rounded,
                      label: english ? 'Low Stock' : 'လက်ကျန်နည်း',
                      value: '$lowCount',
                      accentColor: lowCount > 0
                          ? PosColors.warning
                          : PosColors.success,
                      onTap: () =>
                          setState(() => _filter = _InventoryFilter.lowStock),
                    ),
                    PosKpiTile(
                      icon: Icons.error_outline_rounded,
                      label: english ? 'Out of Stock' : 'ကုန်နေသည်',
                      value:
                          '${allItems.where((i) => !i.isArchived && i.qtyOnHand <= 0).length}',
                      accentColor:
                          allItems.any((i) => !i.isArchived && i.qtyOnHand <= 0)
                          ? PosColors.danger
                          : PosColors.success,
                    ),
                  ],
                ),
                if (canManage) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('import_products_button'),
                        onPressed: () => showProductImportDialog(context),
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: const Text('CSV / Excel Import'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        key: const Key('add_product_button'),
                        onPressed: () =>
                            _openCreateProductDialog(canEditCost: canEditCost),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(english ? 'New Product' : 'ပစ္စည်းအသစ်'),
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
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: english
                        ? 'Search stock (name / SKU / barcode / variant)...'
                        : 'Stock ရှာဖွေရန် (အမည် / SKU / Barcode / Variant)...',
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        key: const Key('inv_filter_all'),
                        avatar: const Icon(Icons.inventory_2_outlined, size: 16),
                        label: Text(
                          english
                              ? 'All Stock ($activeCount)'
                              : 'Stock အားလုံး ($activeCount)',
                        ),
                        selected: _filter == _InventoryFilter.all,
                        onSelected: (_) =>
                            setState(() => _filter = _InventoryFilter.all),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('inv_filter_low'),
                        avatar: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: lowCount > 0
                              ? PosColors.warning
                              : PosColors.textSecondary,
                        ),
                        label: Text(
                          english
                              ? 'Low Stock ($lowCount)'
                              : 'လက်ကျန်နည်း ($lowCount)',
                        ),
                        selected: _filter == _InventoryFilter.lowStock,
                        onSelected: (_) =>
                            setState(() => _filter = _InventoryFilter.lowStock),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('inv_filter_movements'),
                        avatar: const Icon(Icons.history, size: 16),
                        label: Text(
                          english
                              ? 'Stock History (${movements.length})'
                              : 'အဝင်/အထွက် (${movements.length})',
                        ),
                        selected: _filter == _InventoryFilter.movements,
                        onSelected: (_) => setState(
                          () => _filter = _InventoryFilter.movements,
                        ),
                      ),
                      if (archivedCount > 0) ...[
                        const SizedBox(width: 8),
                        ChoiceChip(
                          key: const Key('inv_filter_archived'),
                          avatar: const Icon(Icons.archive_outlined, size: 16),
                          label: Text(
                            english
                                ? 'Archived ($archivedCount)'
                                : 'Archive လုပ်ထားသည် ($archivedCount)',
                          ),
                          selected: _filter == _InventoryFilter.archived,
                          onSelected: (_) => setState(
                            () => _filter = _InventoryFilter.archived,
                          ),
                        ),
                      ],
                      if (!canViewCost) ...[
                        const SizedBox(width: 8),
                        ActionChip(
                          key: const Key('inventory_unlock_cost_button'),
                          avatar: const Icon(Icons.lock_outline, size: 15),
                          label: Text(
                            english
                                ? 'PIN to view cost'
                                : 'အရင်းဈေးကြည့်ရန် PIN',
                          ),
                          onPressed: () async {
                            final approver = await requestManagerApproval(
                              context,
                              ref,
                              actionTitle: english
                                  ? 'View cost price'
                                  : 'အရင်းဈေး (Cost Price) ကြည့်ရှုရန်',
                            );
                            if (approver != null) {
                              await ref
                                  .read(inventoryNotifierProvider.notifier)
                                  .unlockProfitWithManagerPin(approver);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                if (lowCount > 0 && _filter == _InventoryFilter.all) ...[
                  const SizedBox(height: 8),
                  Container(
                    key: const Key('inventory_low_stock_banner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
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
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            english
                                ? 'Warning: $lowCount item(s) are low or out of stock.'
                                : 'သတိပေးချက်: ပစ္စည်း $lowCount မျိုး Stock နည်းနေပါသည် (သို့မဟုတ်) ကုန်နေပါသည်။',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: PosColors.textPrimary,
                            ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => setState(
                            () => _filter = _InventoryFilter.lowStock,
                          ),
                          child: Text(english ? 'View' : 'ကြည့်မည်'),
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
                            text: 'ပစ္စည်းလှုပ်ရှားမှု မှတ်တမ်း မရှိသေးပါ။',
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: filteredMovements.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => _StockMovementTile(
                          movement: filteredMovements[index],
                          english: english,
                        ),
                      ),
              ),
            )
          else
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  final compact = _viewMode == _StockViewMode.compact;
                  return RefreshIndicator(
                    onRefresh: _load,
                    child: items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 60),
                              _InventoryEmptyState(
                                icon: Icons.inventory_2_outlined,
                                text: _search.trim().isNotEmpty
                                    ? (english
                                          ? 'No matching products.'
                                          : 'ရှာဖွေမှုနှင့် ကိုက်ညီသော ပစ္စည်းမရှိပါ။')
                                    : _filter == _InventoryFilter.lowStock
                                    ? (english
                                          ? 'No low-stock products.'
                                          : 'Stock နည်းသော ပစ္စည်းမရှိပါ။')
                                    : _filter == _InventoryFilter.archived
                                    ? (english
                                          ? 'No archived products.'
                                          : 'Archive လုပ်ထားသော ပစ္စည်း မရှိပါ။')
                                    : (english
                                          ? 'No stock items yet.'
                                          : 'Stock စာရင်း မရှိသေးပါ။'),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: compact
                                ? const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  )
                                : const EdgeInsets.all(14),
                            itemCount: items.length + (wide ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (wide && index == 0) {
                                return _StockTableHeader(
                                  english: english,
                                  canViewCost: canViewCost,
                                  compact: compact,
                                );
                              }
                              final itemIndex = index - (wide ? 1 : 0);
                              final item = items[itemIndex];
                              if (compact) {
                                return _CompactStockRow(
                                  item: item,
                                  bulkUnit: productsById[item.productId]
                                      ?.preferredPurchaseUnit,
                                  wide: wide,
                                  isFirst: !wide && itemIndex == 0,
                                  isLast: itemIndex == items.length - 1,
                                  expanded: _expandedProductIds.contains(
                                    item.productId,
                                  ),
                                  canManage: canManage,
                                  canViewCost: canViewCost,
                                  english: english,
                                  onToggleExpand: () =>
                                      _toggleExpanded(item.productId),
                                  onEditPhoto: () => _editProductPhoto(item),
                                  onPrintBarcode: () =>
                                      _printProductBarcode(item),
                                  onEditProduct: () => _openEditProductDialog(
                                    item,
                                    canEditCost: canEditCost,
                                  ),
                                  onViewLog: () => _openProductLogDialog(item),
                                  onAddVariant: () =>
                                      _openAddVariantDialog(item),
                                  onAdjust: () => _openAdjustDialog(
                                    item,
                                    canEditCost: canEditCost,
                                  ),
                                  onArchive: () => _archiveProduct(item),
                                  onRestore: () => _restoreProduct(item),
                                  onDelete: () =>
                                      _deleteProductPermanently(item),
                                );
                              }
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _StockItemCard(
                                  item: item,
                                  wide: wide,
                                  canManage: canManage,
                                  canViewCost: canViewCost,
                                  english: english,
                                  onEditPhoto: () => _editProductPhoto(item),
                                  onPrintBarcode: () =>
                                      _printProductBarcode(item),
                                  onEditProduct: () => _openEditProductDialog(
                                    item,
                                    canEditCost: canEditCost,
                                  ),
                                  onViewLog: () => _openProductLogDialog(item),
                                  onAddVariant: () =>
                                      _openAddVariantDialog(item),
                                  onAdjust: () => _openAdjustDialog(
                                    item,
                                    canEditCost: canEditCost,
                                  ),
                                  onArchive: () => _archiveProduct(item),
                                  onRestore: () => _restoreProduct(item),
                                  onDelete: () =>
                                      _deleteProductPermanently(item),
                                ),
                              );
                            },
                          ),
                  );
                },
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

class _AdjustStockDialog extends ConsumerStatefulWidget {
  const _AdjustStockDialog({required this.item, this.canEditCost = false});

  final InventoryItem item;
  final bool canEditCost;

  @override
  ConsumerState<_AdjustStockDialog> createState() => _AdjustStockDialogState();
}

class _AdjustStockDialogState extends ConsumerState<_AdjustStockDialog> {
  StockAdjustmentType _type = StockAdjustmentType.purchaseReceive;
  final _qtyController = TextEditingController(text: '10');
  final _noteController = TextEditingController();
  late final TextEditingController _thresholdController;
  late final TextEditingController _costController;
  String? _error;

  static const _deductionReasonsMy = [
    'ပျက်စီး/ကွဲအက်',
    'ပျောက်ဆုံး',
    'သက်တမ်းကုန် (Expired)',
    'ဆိုင်သုံး',
  ];

  static const _deductionReasonsEn = [
    'Damaged / Broken',
    'Lost / Missing',
    'Expired',
    'Shop use',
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

  void _submit(bool english) {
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
      setState(
        () => _error = english
            ? 'Please enter a quantity or change alert/cost.'
            : 'အရေအတွက် ထည့်သွင်းပါ။',
      );
      return;
    }
    if (newThreshold != null && newThreshold < 0) {
      setState(
        () => _error = english
            ? 'Alert threshold cannot be negative.'
            : 'သတိပေးအဆင့်သည် 0 ထက် မနည်းရပါ။',
      );
      return;
    }
    if (newCost != null && newCost < 0) {
      setState(
        () => _error = english
            ? 'Cost price cannot be negative.'
            : 'အရင်းဈေးသည် 0 ထက် မနည်းရပါ။',
      );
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

  Widget _buildStatChip({
    required String label,
    required String value,
    required Color valueColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bgColor,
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

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final signed = _computedSignedQty;
    final nextBalance = widget.item.qtyOnHand + signed;
    final baseUnit = widget.item.baseUnitName;
    final isDeduction = _type.isDeduction;
    final accentColor = isDeduction ? PosColors.danger : PosColors.primary;
    final reasons = english ? _deductionReasonsEn : _deductionReasonsMy;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 720),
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
                      color: isDeduction
                          ? PosColors.danger.withValues(alpha: 0.12)
                          : PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isDeduction
                          ? Icons.remove_circle_outline_rounded
                          : Icons.tune_rounded,
                      color: isDeduction
                          ? PosColors.danger
                          : PosColors.primaryDark,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english
                              ? 'Adjust Stock — ${widget.item.name}'
                              : '${widget.item.name} Stock ပြင်ဆင်ရန်',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.item.sku} · ${english ? 'Stock in / out / damage' : 'Stock အဝင် / အထွက် / ပျက်စီး ညှိနှိုင်းရန်'}',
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
                    onPressed: () => Navigator.of(context).pop(),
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
                    // Live stock preview strip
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
                          _buildStatChip(
                            label: english ? 'Current stock' : 'လက်ရှိလက်ကျန်',
                            value:
                                '${formatQty(widget.item.qtyOnHand)} $baseUnit',
                            valueColor: PosColors.textPrimary,
                            bgColor: PosColors.surfaceMuted,
                          ),
                          if (signed != 0)
                            _buildStatChip(
                              label: english ? 'Change' : 'အပြောင်းအလဲ',
                              value:
                                  '${signed > 0 ? '+' : ''}${formatQty(signed)} $baseUnit',
                              valueColor: signed < 0
                                  ? PosColors.danger
                                  : PosColors.primaryDark,
                              bgColor: signed < 0
                                  ? PosColors.danger.withValues(alpha: 0.08)
                                  : PosColors.primaryLight.withValues(
                                      alpha: 0.45,
                                    ),
                            ),
                          _buildStatChip(
                            label: english ? 'New stock' : 'လက်ကျန်အသစ်',
                            value: '${formatQty(nextBalance)} $baseUnit',
                            valueColor: nextBalance <= 0
                                ? PosColors.danger
                                : PosColors.success,
                            bgColor: nextBalance <= 0
                                ? PosColors.danger.withValues(alpha: 0.08)
                                : PosColors.success.withValues(alpha: 0.08),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Section 1: Type & Quantity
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
                          Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: accentColor,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Text(
                                  '1',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Adjustment Type & Quantity'
                                      : 'ပြင်ဆင်မှုအမျိုးအစားနှင့် အရေအတွက်',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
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
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: _type == StockAdjustmentType.adjustment
                                  ? (english
                                        ? 'Quantity change (+/- $baseUnit)'
                                        : 'အပြောင်းအလဲ အရေအတွက် (+/- $baseUnit)')
                                  : isDeduction
                                  ? (english
                                        ? 'Quantity to deduct ($baseUnit)'
                                        : 'နှုတ်မည့် အရေအတွက် ($baseUnit)')
                                  : (english
                                        ? 'Quantity to add ($baseUnit)'
                                        : 'ထပ်တိုးမည့် အရေအတွက် ($baseUnit)'),
                              suffixText: baseUnit,
                              prefixIcon: Icon(
                                isDeduction
                                    ? Icons.remove_circle_outline
                                    : Icons.add_circle_outline,
                                size: 20,
                                color: accentColor,
                              ),
                            ),
                          ),
                          if (isDeduction) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: reasons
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
                              labelText: isDeduction
                                  ? (english
                                        ? 'Reason for damage / loss'
                                        : 'ပျက်စီး/ပျောက်ဆုံး အကြောင်းအရင်း')
                                  : (english
                                        ? 'Note'
                                        : 'မှတ်ချက်'),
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
                    const SizedBox(height: 12),

                    // Section 2: Threshold & Cost (optional)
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
                          Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: PosColors.primary,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Text(
                                  '2',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Alert Level & Cost (Optional)'
                                      : 'သတိပေးအဆင့်နှင့် အရင်းဈေး (ပြင်လိုပါက)',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('adjust_threshold_field'),
                            controller: _thresholdController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Low-stock alert threshold ($baseUnit)'
                                  : 'Stock နည်းသတိပေးအဆင့် ($baseUnit)',
                              prefixIcon: const Icon(
                                Icons.notifications_active_outlined,
                                size: 20,
                              ),
                              isDense: true,
                            ),
                          ),
                          if (widget.canEditCost) ...[
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('adjust_cost_price_field'),
                              controller: _costController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: english
                                    ? 'Cost price / $baseUnit (MMK)'
                                    : '၁ $baseUnit အရင်းဈေး (ကျပ်)',
                                prefixIcon: const Icon(
                                  Icons.price_change_outlined,
                                  size: 20,
                                ),
                                isDense: true,
                              ),
                            ),
                          ],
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
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('confirm_adjust_button'),
                    onPressed: () => _submit(english),
                    icon: Icon(
                      isDeduction
                          ? Icons.remove_circle_outline
                          : Icons.save_outlined,
                      size: 18,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                    ),
                    label: Text(
                      isDeduction
                          ? (english ? 'Deduct Stock' : 'စာရင်းနှုတ်မည်')
                          : (english ? 'Save Changes' : 'သိမ်းဆည်းမည်'),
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

class _StockViewModeToggle extends StatelessWidget {
  const _StockViewModeToggle({
    required this.mode,
    required this.english,
    required this.onChanged,
  });

  final _StockViewMode mode;
  final bool english;
  final ValueChanged<_StockViewMode> onChanged;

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
            key: const Key('inv_view_compact'),
            selected: mode == _StockViewMode.compact,
            icon: Icons.table_rows_outlined,
            tooltip: english ? 'Compact view' : 'ကျစ်လစ်စွာကြည့်မည်',
            onTap: () => onChanged(_StockViewMode.compact),
          ),
          _buildSegment(
            key: const Key('inv_view_detailed'),
            selected: mode == _StockViewMode.detailed,
            icon: Icons.view_agenda_outlined,
            tooltip: english ? 'Detailed view' : 'အသေးစိတ်ကြည့်မည်',
            onTap: () => onChanged(_StockViewMode.detailed),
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

class _StockTableHeader extends StatelessWidget {
  const _StockTableHeader({
    required this.english,
    required this.canViewCost,
    this.compact = false,
  });

  final bool english;
  final bool canViewCost;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const headerStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: PosColors.textSecondary,
    );
    if (compact) {
      return Container(
        padding: const EdgeInsets.fromLTRB(13, 8, 12, 8),
        decoration: BoxDecoration(
          color: PosColors.surfaceMuted,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          border: Border.all(color: PosColors.border),
        ),
        child: Row(
          children: [
            const SizedBox(width: 46),
            Expanded(
              child: Text(english ? 'Product' : 'ပစ္စည်း', style: headerStyle),
            ),
            SizedBox(
              width: 108,
              child: Text(
                english ? 'Quantity' : 'အရေအတွက်',
                style: headerStyle,
              ),
            ),
            SizedBox(
              width: 104,
              child: Text(
                english ? 'Status' : 'အခြေအနေ',
                style: headerStyle,
              ),
            ),
            if (canViewCost)
              SizedBox(
                width: 96,
                child: Text(english ? 'Cost' : 'အရင်း', style: headerStyle),
              ),
            const SizedBox(width: 132),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 8, 13, 10),
      child: Row(
        children: [
          const SizedBox(width: 60),
          Expanded(
            child: Text(english ? 'Product' : 'ပစ္စည်း', style: headerStyle),
          ),
          SizedBox(
            width: 100,
            child: Text(
              english ? 'Quantity' : 'အရေအတွက်',
              style: headerStyle,
            ),
          ),
          SizedBox(
            width: 110,
            child: Text(english ? 'Status' : 'အခြေအနေ', style: headerStyle),
          ),
          if (canViewCost)
            SizedBox(
              width: 100,
              child: Text(english ? 'Cost' : 'အရင်း', style: headerStyle),
            ),
          const SizedBox(width: 128),
        ],
      ),
    );
  }
}

enum _StockAction {
  edit,
  log,
  photo,
  barcode,
  variant,
  adjust,
  archive,
  restore,
  delete,
}

class _StockActionsMenu extends StatelessWidget {
  const _StockActionsMenu({
    required this.sku,
    required this.english,
    required this.onEditProduct,
    required this.onViewLog,
    required this.onEditPhoto,
    required this.onPrintBarcode,
    required this.onAddVariant,
    required this.onAdjust,
    required this.onArchive,
    required this.onRestore,
    required this.onDelete,
    this.isArchived = false,
    this.compact = false,
  });

  final String sku;
  final bool english;
  final VoidCallback onEditProduct;
  final VoidCallback onViewLog;
  final VoidCallback onEditPhoto;
  final VoidCallback onPrintBarcode;
  final VoidCallback onAddVariant;
  final VoidCallback onAdjust;
  final VoidCallback onArchive;
  final VoidCallback onRestore;
  final VoidCallback onDelete;
  final bool isArchived;
  final bool compact;

  Widget _item(IconData icon, String label) => Row(
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: 8),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_StockAction>(
      key: Key('stock_actions_$sku'),
      tooltip: english ? 'Product actions' : 'ပစ္စည်း လုပ်ဆောင်ချက်များ',
      icon: Icon(Icons.more_vert, size: compact ? 20 : 22),
      padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
      constraints: compact
          ? const BoxConstraints(minWidth: 32, minHeight: 32)
          : null,
      onSelected: (action) {
        switch (action) {
          case _StockAction.edit:
            onEditProduct();
          case _StockAction.log:
            onViewLog();
          case _StockAction.photo:
            onEditPhoto();
          case _StockAction.barcode:
            onPrintBarcode();
          case _StockAction.variant:
            onAddVariant();
          case _StockAction.adjust:
            onAdjust();
          case _StockAction.archive:
            onArchive();
          case _StockAction.restore:
            onRestore();
          case _StockAction.delete:
            onDelete();
        }
      },
      itemBuilder: (_) => [
        if (!isArchived) ...[
          PopupMenuItem(
            key: Key('edit_product_$sku'),
            value: _StockAction.edit,
            child: _item(
              Icons.edit_outlined,
              english ? 'Edit product' : 'ပစ္စည်းပြင်ဆင်မည်',
            ),
          ),
        ],
        PopupMenuItem(
          key: Key('product_log_$sku'),
          value: _StockAction.log,
          child: _item(
            Icons.history,
            english ? 'Product log' : 'ပစ္စည်းမှတ်တမ်း',
          ),
        ),
        if (!isArchived) ...[
          PopupMenuItem(
            key: Key('adjust_stock_$sku'),
            value: _StockAction.adjust,
            child: _item(
              Icons.tune,
              english ? 'Adjust stock' : 'Stock ညှိမည်',
            ),
          ),
          PopupMenuItem(
            value: _StockAction.photo,
            child: _item(
              Icons.photo_outlined,
              english ? 'Edit photo' : 'ပုံပြင်မည်',
            ),
          ),
          PopupMenuItem(
            value: _StockAction.barcode,
            child: _item(
              Icons.qr_code_2,
              english ? 'Print barcode' : 'Barcode ပုံနှိပ်မည်',
            ),
          ),
          PopupMenuItem(
            value: _StockAction.variant,
            child: _item(
              Icons.layers_outlined,
              english ? 'Add variant' : 'Variant ထည့်မည်',
            ),
          ),
          PopupMenuItem(
            key: Key('archive_product_$sku'),
            value: _StockAction.archive,
            child: _item(
              Icons.archive_outlined,
              english ? 'Archive (hide from POS)' : 'Archive လုပ်မည် (POS မှ ဖျောက်)',
            ),
          ),
        ],
        if (isArchived)
          PopupMenuItem(
            key: Key('restore_product_$sku'),
            value: _StockAction.restore,
            child: _item(
              Icons.unarchive_outlined,
              english ? 'Restore product' : 'ပြန်ဖွင့်မည် (Restore)',
            ),
          ),
        PopupMenuItem(
          key: Key('delete_product_$sku'),
          value: _StockAction.delete,
          child: _item(
            Icons.delete_forever_outlined,
            english ? 'Delete permanently' : 'အပြီးဖျက်မည်',
          ),
        ),
      ],
    );
  }
}

class _StockLevelBar extends StatelessWidget {
  const _StockLevelBar({
    required this.qtyOnHand,
    required this.lowStockThreshold,
    required this.color,
  });

  final double qtyOnHand;
  final double lowStockThreshold;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final target = lowStockThreshold > 0 ? lowStockThreshold * 2.5 : 20.0;
    final ratio = qtyOnHand <= 0 ? 0.0 : (qtyOnHand / target).clamp(0.08, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: LinearProgressIndicator(
        value: ratio,
        minHeight: 3,
        backgroundColor: PosColors.border,
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }
}

class _CompactStockRow extends StatelessWidget {
  const _CompactStockRow({
    required this.item,
    this.bulkUnit,
    required this.wide,
    required this.isFirst,
    required this.isLast,
    required this.expanded,
    required this.canManage,
    required this.canViewCost,
    required this.english,
    required this.onToggleExpand,
    required this.onEditProduct,
    required this.onViewLog,
    required this.onPrintBarcode,
    required this.onAddVariant,
    required this.onAdjust,
    required this.onEditPhoto,
    required this.onArchive,
    required this.onRestore,
    required this.onDelete,
  });

  final InventoryItem item;
  final ProductUnit? bulkUnit;
  final bool wide;
  final bool isFirst;
  final bool isLast;
  final bool expanded;
  final bool canManage;
  final bool canViewCost;
  final bool english;
  final VoidCallback onToggleExpand;
  final VoidCallback onEditProduct;
  final VoidCallback onViewLog;
  final VoidCallback onPrintBarcode;
  final VoidCallback onAddVariant;
  final VoidCallback onAdjust;
  final VoidCallback onEditPhoto;
  final VoidCallback onArchive;
  final VoidCallback onRestore;
  final VoidCallback onDelete;

  String? _cartonBreakdown() {
    final u = bulkUnit;
    if (u == null || u.conversionToBase <= 1 || item.qtyOnHand < u.conversionToBase) {
      return null;
    }
    final cartons = (item.qtyOnHand / u.conversionToBase).floor();
    final rem = item.qtyOnHand - (cartons * u.conversionToBase);
    if (rem <= 0.0001) {
      return '$cartons ${u.unitName}';
    }
    return '$cartons ${u.unitName} + ${formatQty(rem)} ${item.baseUnitName}';
  }

  @override
  Widget build(BuildContext context) {
    final out = item.isOutOfStock;
    final low = item.isLowStock;
    final qtyColor = out
        ? PosColors.danger
        : (low ? PosColors.warning : PosColors.primary);
    final hasVariant = item.variant != null && item.variant!.hasAttributes;
    final cartonText = _cartonBreakdown();

    final subtitleParts = <String>[
      item.sku,
      if (hasVariant) item.variant!.summaryLabel,
      ?cartonText,
      if (!wide && canViewCost && item.costPrice > 0) formatMmk(item.costPrice),
    ];

    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(12) : Radius.zero,
      bottom: isLast ? const Radius.circular(12) : Radius.zero,
    );

    return Container(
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
            key: Key('compact_stock_row_${item.sku}'),
            onTap: onToggleExpand,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 3,
                    color: out
                        ? PosColors.danger
                        : (low ? PosColors.warning : Colors.transparent),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Row(
                        children: [
                          ProductPhoto(
                            photoBase64: item.photoBase64,
                            size: 36,
                            radius: 7,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.textPrimary,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  subtitleParts.join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: PosColors.textSecondary,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (wide) ...[
                            SizedBox(
                              width: 108,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: qtyColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    _StockLevelBar(
                                      qtyOnHand: item.qtyOnHand,
                                      lowStockThreshold: item.lowStockThreshold,
                                      color: qtyColor,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 104,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: qtyColor.withValues(alpha: 0.11),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    out
                                        ? (english ? 'Out' : 'ကုန်နေသည်')
                                        : low
                                        ? (english ? 'Low' : 'Stock နည်း')
                                        : (english ? 'In stock' : 'လက်ကျန်ရှိ'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: qtyColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (canViewCost)
                              SizedBox(
                                width: 96,
                                child: Text(
                                  item.costPrice > 0
                                      ? formatMmk(item.costPrice)
                                      : '—',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                            SizedBox(
                              width: 132,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  IconButton(
                                    key: Key('view_product_log_${item.sku}'),
                                    icon: const Icon(Icons.history, size: 19),
                                    tooltip: english
                                        ? 'Product log'
                                        : 'ပစ္စည်းမှတ်တမ်း',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    onPressed: onViewLog,
                                  ),
                                  if (canManage) ...[
                                    IconButton(
                                      key: Key('print_barcode_${item.sku}'),
                                      icon: const Icon(
                                        Icons.qr_code_2,
                                        size: 19,
                                      ),
                                      tooltip: english
                                          ? 'Print barcode'
                                          : 'Barcode ထုတ်',
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      padding: EdgeInsets.zero,
                                      onPressed: onPrintBarcode,
                                    ),
                                    _StockActionsMenu(
                                      sku: item.sku,
                                      english: english,
                                      compact: true,
                                      isArchived: item.isArchived,
                                      onEditProduct: onEditProduct,
                                      onViewLog: onViewLog,
                                      onEditPhoto: onEditPhoto,
                                      onPrintBarcode: onPrintBarcode,
                                      onAddVariant: onAddVariant,
                                      onAdjust: onAdjust,
                                      onArchive: onArchive,
                                      onRestore: onRestore,
                                      onDelete: onDelete,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ] else ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 66),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: qtyColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: qtyColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  SizedBox(
                                    width: 54,
                                    child: _StockLevelBar(
                                      qtyOnHand: item.qtyOnHand,
                                      lowStockThreshold: item.lowStockThreshold,
                                      color: qtyColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              expanded ? Icons.expand_less : Icons.expand_more,
                              size: 18,
                              color: PosColors.textMuted,
                            ),
                            if (canManage)
                              _StockActionsMenu(
                                sku: item.sku,
                                english: english,
                                compact: true,
                                isArchived: item.isArchived,
                                onEditProduct: onEditProduct,
                                onViewLog: onViewLog,
                                onEditPhoto: onEditPhoto,
                                onPrintBarcode: onPrintBarcode,
                                onAddVariant: onAddVariant,
                                onAdjust: onAdjust,
                                onArchive: onArchive,
                                onRestore: onRestore,
                                onDelete: onDelete,
                              )
                            else
                              IconButton(
                                key: Key('view_product_log_${item.sku}'),
                                icon: const Icon(Icons.history, size: 19),
                                tooltip: english
                                    ? 'Product log'
                                    : 'ပစ္စည်းမှတ်တမ်း',
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: onViewLog,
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
              key: Key('compact_stock_details_${item.sku}'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: const BoxDecoration(
                color: PosColors.surface,
                border: Border(top: BorderSide(color: PosColors.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      _InfoPill(icon: Icons.qr_code, text: item.sku),
                      if (bulkUnit != null && bulkUnit!.conversionToBase > 1)
                        _InfoPill(
                          icon: Icons.inventory_2_outlined,
                          text:
                              '1 ${bulkUnit!.unitName} = ${formatQty(bulkUnit!.conversionToBase)} ${item.baseUnitName}'
                              '${cartonText != null ? ' ($cartonText)' : ''}',
                          color: PosColors.primaryDark,
                        ),
                      if (item.barcodes.isNotEmpty)
                        _InfoPill(
                          icon: Icons.qr_code_2,
                          text: item.barcodes.join(', '),
                        ),
                      if (canViewCost && item.costPrice > 0)
                        _InfoPill(
                          icon: Icons.price_change_outlined,
                          text: english
                              ? 'Cost: ${formatMmk(item.costPrice)}'
                              : 'အရင်း: ${formatMmk(item.costPrice)}',
                        ),
                      _InfoPill(
                        icon: Icons.notifications_none_rounded,
                        text: english
                            ? 'Alert <= ${formatQty(item.lowStockThreshold)} ${item.baseUnitName}'
                            : 'သတိပေး <= ${formatQty(item.lowStockThreshold)} ${item.baseUnitName}',
                      ),
                      if (out)
                        _InfoPill(
                          icon: Icons.error_outline,
                          text: english ? 'Out of stock' : 'ကုန်နေသည်',
                          color: PosColors.danger,
                        )
                      else if (low)
                        _InfoPill(
                          icon: Icons.warning_amber_rounded,
                          text: english ? 'Low stock' : 'Stock နည်းနေသည်',
                          color: PosColors.warning,
                        ),
                      if (hasVariant) ...[
                        if (item.variant!.color?.isNotEmpty == true)
                          _VariantTag(
                            english
                                ? 'Color: ${item.variant!.color}'
                                : 'အရောင်: ${item.variant!.color}',
                          ),
                        if (item.variant!.size?.isNotEmpty == true)
                          _VariantTag(
                            english
                                ? 'Size: ${item.variant!.size}'
                                : 'ဆိုဒ်: ${item.variant!.size}',
                          ),
                        if (item.variant!.flavor?.isNotEmpty == true)
                          _VariantTag(
                            english
                                ? 'Flavor: ${item.variant!.flavor}'
                                : 'အရသာ: ${item.variant!.flavor}',
                          ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (canManage) ...[
                        _CompactActionButton(
                          icon: Icons.tune,
                          label: english ? 'Adjust' : 'Stock ညှိ',
                          highlighted: true,
                          onPressed: onAdjust,
                        ),
                        _CompactActionButton(
                          icon: Icons.edit_outlined,
                          label: english ? 'Edit' : 'ပြင်ဆင်',
                          onPressed: onEditProduct,
                        ),
                        _CompactActionButton(
                          icon: Icons.qr_code_2,
                          label: english ? 'Barcode' : 'Barcode',
                          onPressed: onPrintBarcode,
                        ),
                        _CompactActionButton(
                          icon: Icons.photo_outlined,
                          label: english ? 'Photo' : 'ပုံ',
                          onPressed: onEditPhoto,
                        ),
                        _CompactActionButton(
                          icon: Icons.layers_outlined,
                          label: english ? 'Variant' : 'Variant',
                          onPressed: onAddVariant,
                        ),
                      ],
                      _CompactActionButton(
                        icon: Icons.history,
                        label: english ? 'Log' : 'မှတ်တမ်း',
                        onPressed: onViewLog,
                      ),
                    ],
                  ),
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

class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        backgroundColor: highlighted ? PosColors.primaryLight : Colors.white,
        foregroundColor: highlighted
            ? PosColors.primaryDark
            : PosColors.textPrimary,
        side: BorderSide(
          color: highlighted ? PosColors.primary : PosColors.border,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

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
    required this.wide,
    required this.canManage,
    required this.canViewCost,
    required this.english,
    required this.onEditProduct,
    required this.onViewLog,
    required this.onPrintBarcode,
    required this.onAddVariant,
    required this.onAdjust,
    required this.onEditPhoto,
    required this.onArchive,
    required this.onRestore,
    required this.onDelete,
  });

  final InventoryItem item;
  final bool wide;
  final bool canManage;
  final bool canViewCost;
  final bool english;
  final VoidCallback onEditProduct;
  final VoidCallback onViewLog;
  final VoidCallback onPrintBarcode;
  final VoidCallback onAddVariant;
  final VoidCallback onAdjust;
  final VoidCallback onEditPhoto;
  final VoidCallback onArchive;
  final VoidCallback onRestore;
  final VoidCallback onDelete;

  Widget _actions() => _StockActionsMenu(
    sku: item.sku,
    english: english,
    isArchived: item.isArchived,
    onEditProduct: onEditProduct,
    onViewLog: onViewLog,
    onEditPhoto: onEditPhoto,
    onPrintBarcode: onPrintBarcode,
    onAddVariant: onAddVariant,
    onAdjust: onAdjust,
    onArchive: onArchive,
    onRestore: onRestore,
    onDelete: onDelete,
  );

  @override
  Widget build(BuildContext context) {
    final out = item.isOutOfStock;
    final low = item.isLowStock;
    final qtyColor = out
        ? PosColors.danger
        : (low ? PosColors.warning : PosColors.primary);
    final hasVariant = item.variant != null && item.variant!.hasAttributes;

    if (wide) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: PosColors.border),
        ),
        child: Row(
          children: [
            ProductPhoto(photoBase64: item.photoBase64, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    item.sku,
                    style: const TextStyle(
                      color: PosColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  if (hasVariant)
                    Text(
                      item.variant!.summaryLabel,
                      style: const TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: 100,
              child: Text(
                '${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                style: TextStyle(color: qtyColor, fontWeight: FontWeight.w700),
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                out
                    ? (english ? 'Out of stock' : 'ကုန်နေသည်')
                    : low
                    ? (english ? 'Low stock' : 'Stock နည်း')
                    : (english ? 'In stock' : 'လက်ကျန်ရှိ'),
                style: TextStyle(color: qtyColor, fontWeight: FontWeight.w600),
              ),
            ),
            if (canViewCost)
              SizedBox(
                width: 100,
                child: Text(
                  item.costPrice > 0 ? formatMmk(item.costPrice) : '—',
                ),
              ),
            SizedBox(
              width: 128,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    key: Key('view_product_log_${item.sku}'),
                    icon: const Icon(Icons.history, size: 20),
                    tooltip: english ? 'Product log' : 'ပစ္စည်းမှတ်တမ်း',
                    visualDensity: VisualDensity.compact,
                    onPressed: onViewLog,
                  ),
                  if (canManage) ...[
                    IconButton(
                      key: Key('print_barcode_${item.sku}'),
                      icon: const Icon(Icons.qr_code_2, size: 20),
                      tooltip: english ? 'Print barcode' : 'Barcode ထုတ်',
                      visualDensity: VisualDensity.compact,
                      onPressed: onPrintBarcode,
                    ),
                    _actions(),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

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
              ProductPhoto(photoBase64: item.photoBase64, size: 64, radius: 12),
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
              IconButton(
                key: Key('view_product_log_${item.sku}'),
                icon: const Icon(Icons.history),
                tooltip: english ? 'Product log' : 'ပစ္စည်းမှတ်တမ်း',
                visualDensity: VisualDensity.compact,
                onPressed: onViewLog,
              ),
              if (canManage) ...[
                IconButton(
                  key: Key('print_barcode_${item.sku}'),
                  icon: const Icon(Icons.qr_code_2),
                  visualDensity: VisualDensity.compact,
                  onPressed: onPrintBarcode,
                ),
                _actions(),
              ],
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
                  text: english
                      ? 'Cost: ${formatMmk(item.costPrice)}'
                      : 'အရင်း: ${formatMmk(item.costPrice)}',
                ),
              _InfoPill(
                icon: Icons.notifications_none_rounded,
                text: english
                    ? 'Low-stock alert: ${formatQty(item.lowStockThreshold)} ${item.baseUnitName}'
                    : 'Low-stock သတိပေး: ${formatQty(item.lowStockThreshold)} ${item.baseUnitName}',
              ),
              if (out)
                _InfoPill(
                  icon: Icons.error_outline,
                  text: english ? 'Out of stock' : 'ကုန်နေသည်',
                  color: PosColors.danger,
                )
              else if (low)
                _InfoPill(
                  icon: Icons.warning_amber_rounded,
                  text: english ? 'Low stock' : 'Stock နည်းနေသည်',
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
                  _VariantTag(
                    english
                        ? 'Color: ${item.variant!.color}'
                        : 'အရောင်: ${item.variant!.color}',
                  ),
                if (item.variant!.size?.isNotEmpty == true)
                  _VariantTag(
                    english
                        ? 'Size: ${item.variant!.size}'
                        : 'ဆိုဒ်: ${item.variant!.size}',
                  ),
                if (item.variant!.flavor?.isNotEmpty == true)
                  _VariantTag(
                    english
                        ? 'Flavor: ${item.variant!.flavor}'
                        : 'အရသာ: ${item.variant!.flavor}',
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
  const _StockMovementTile({required this.movement, required this.english});

  final StockMovement movement;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final isNeg = movement.qtyChange < 0;
    final color = isNeg ? PosColors.danger : PosColors.success;
    final sign = movement.qtyChange > 0 ? '+' : '';
    final typeLabel = switch (movement.movementType) {
      'PURCHASE_RECEIVE' => english ? 'Purchase receive' : 'ကုန်အဝင်',
      'ADJUSTMENT' => english ? 'Adjustment' : 'ညှိနှိုင်း',
      'DAMAGE' => english ? 'Damage' : 'ပျက်စီး',
      'LOSS' => english ? 'Loss / expired' : 'ပျောက်ဆုံး',
      'SALE' => english ? 'Sale' : 'အရောင်း',
      'VOID_RESTORE' => english ? 'Void restore' : 'Void ပြန်ထည့်',
      'REFUND_RETURN' => english ? 'Refund return' : 'Refund ပြန်ဝင်',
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
                  english
                      ? 'Left ${formatQty(movement.balanceAfter)} ${movement.baseUnitName}'
                      : 'ကျန် ${formatQty(movement.balanceAfter)} ${movement.baseUnitName}',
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

const List<String> _defaultUnitPresets = [
  'ခု',
  'ဘူး',
  'ထုပ်',
  'ပုလင်း',
  'ကဒ်',
  'တွဲ',
  'ဖာ',
  'ကီလို',
  'ပိဿာ',
  'လီတာ',
];

class _PackagingUnitRowControllers {
  _PackagingUnitRowControllers({
    this.id,
    String unitName = 'ဖာ',
    String conversion = '24',
    String price = '',
  }) : unitName = TextEditingController(text: unitName),
       conversion = TextEditingController(text: conversion),
       price = TextEditingController(text: price);

  final String? id;
  final TextEditingController unitName;
  final TextEditingController conversion;
  final TextEditingController price;

  void dispose() {
    unitName.dispose();
    conversion.dispose();
    price.dispose();
  }
}

class _PackagingUnitsEditor extends StatelessWidget {
  const _PackagingUnitsEditor({
    required this.rows,
    required this.baseUnitName,
    required this.english,
    required this.addButtonKey,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
  });

  final List<_PackagingUnitRowControllers> rows;
  final String baseUnitName;
  final bool english;
  final Key addButtonKey;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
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
              const Icon(
                Icons.inventory_2_outlined,
                size: 18,
                color: PosColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      english
                          ? 'Carton / Bulk Purchase Units'
                          : 'ဖာ / ကတ် အဝယ်ယူနစ်များ',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      english
                          ? 'Order by carton in PO & resell by "$baseUnitName" in POS'
                          : 'PO တွင် ဖာ/ကတ်ဖြင့် မှာယူပြီး POS တွင် "$baseUnitName" ဖြင့် လက်လီရောင်းရန်',
                      style: const TextStyle(
                        fontSize: 11,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                key: addButtonKey,
                onPressed: onAdd,
                icon: const Icon(Icons.add, size: 16),
                label: Text(english ? 'Add Carton' : 'ဖာ/ကတ် ထည့်'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: PosColors.primaryDark,
                  backgroundColor: PosColors.primaryLight.withValues(
                    alpha: 0.65,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...List.generate(rows.length, (i) {
              final r = rows[i];
              final unitLabel = r.unitName.text.trim().isEmpty
                  ? (english ? 'Carton' : 'ဖာ')
                  : r.unitName.text.trim();
              return Container(
                margin: EdgeInsets.only(bottom: i == rows.length - 1 ? 0 : 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: r.unitName,
                            onChanged: (_) => onChanged(),
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Unit name (e.g. Carton, Pack)'
                                  : 'ယူနစ်အမည် (ဥပမာ - ဖာ၊ ကတ်)',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: english ? 'Remove' : 'ဖယ်ရှားမည်',
                          onPressed: () => onRemove(i),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: PosColors.danger,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: r.conversion,
                      onChanged: (_) => onChanged(),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: english
                            ? '$baseUnitName inside 1 $unitLabel'
                            : '၁ $unitLabel တွင် ပါဝင်သော $baseUnitName',
                        suffixText: baseUnitName,
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: r.price,
                      onChanged: (_) => onChanged(),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: english
                            ? 'Selling price for 1 $unitLabel (MMK)'
                            : '၁ $unitLabel ရောင်းဈေး (ကျပ်)',
                        hintText: english
                            ? 'Auto-calculated if blank'
                            : 'မထည့်ပါက အလိုအလျောက် တွက်မည်',
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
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
  final List<_PackagingUnitRowControllers> _pkgRows = [];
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
    for (final row in _pkgRows) {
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

  List<PackagingUnitInput>? _collectPackagingUnits() {
    final result = <PackagingUnitInput>[];
    for (var i = 0; i < _pkgRows.length; i++) {
      final r = _pkgRows[i];
      final uName = r.unitName.text.trim();
      final conv = double.tryParse(r.conversion.text.trim()) ?? 0;
      if (uName.isEmpty && conv == 0) continue;
      if (uName.isEmpty || uName.toLowerCase() == _unitName.trim().toLowerCase()) {
        setState(
          () => _variantError =
              'ဖာ/ကတ် ယူနစ်အမည်သည် လက်လီယူနစ် ($_unitName) နှင့် မတူရပါ။',
        );
        return null;
      }
      if (conv <= 1) {
        setState(
          () => _variantError =
              '၁ $uName တွင် ပါဝင်သော $_unitName အရေအတွက်သည် ၁ ထက် ကြီးရပါမည်။',
        );
        return null;
      }
      final priceText = r.price.text.trim();
      final price = priceText.isEmpty ? null : int.tryParse(priceText);
      result.add(
        PackagingUnitInput(
          id: r.id,
          unitName: uName,
          conversionToBase: conv,
          retailPrice: price,
          wholesalePrice: price,
        ),
      );
    }
    return result;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final pkgUnits = _collectPackagingUnits();
    if (pkgUnits == null) return;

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
          extraUnits: pkgUnits,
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
        extraUnits: pkgUnits,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final catalog = ref.watch(catalogNotifierProvider);
    final categories = catalog.categories;
    final validCategoryId =
        categories.any((c) => c.id == _categoryId) ? _categoryId : null;
    final unitOptions = <String>{
      ..._defaultUnitPresets,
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
                        final photo = await editProductPhoto(
                          context,
                          _photoBase64,
                        );
                        if (mounted && photo != null) {
                          setState(
                            () => _photoBase64 = photo.isEmpty ? null : photo,
                          );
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
                  decoration: InputDecoration(
                    labelText: english ? 'Product name *' : 'ပစ္စည်းအမည် *',
                    hintText: english
                        ? 'e.g. Coca-Cola 330ml'
                        : 'ဥပမာ - ကိုကာကိုလာ 330ml',
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'အမည်ထည့်ပါ' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'cat_${validCategoryId}_${categories.length}',
                        ),
                        initialValue: validCategoryId,
                        isExpanded: true,
                        menuMaxHeight: 280,
                        borderRadius: BorderRadius.circular(12),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        decoration: InputDecoration(
                          labelText: english ? 'Category' : 'အမျိုးအစား',
                          prefixIcon: const Icon(
                            Icons.category_outlined,
                            size: 20,
                          ),
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              english ? 'None' : 'မရွေးပါ',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...categories.map(
                            (c) => DropdownMenuItem<String?>(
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
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        key: const Key('create_category_button'),
                        onPressed: _createCategory,
                        icon: const Icon(Icons.add, size: 17),
                        label: Text(english ? 'New' : 'အသစ်'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('unit_$_unitName'),
                        initialValue: _unitName,
                        isExpanded: true,
                        menuMaxHeight: 280,
                        borderRadius: BorderRadius.circular(12),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Retail base unit *'
                              : 'လက်လီရောင်းသည့် အခြေခံယူနစ် *',
                          prefixIcon: const Icon(
                            Icons.straighten_outlined,
                            size: 20,
                          ),
                        ),
                        items: unitOptions
                            .map(
                              (u) => DropdownMenuItem<String>(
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
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        key: const Key('create_unit_button'),
                        onPressed: _createUnit,
                        icon: const Icon(Icons.add, size: 17),
                        label: Text(english ? 'New' : 'အသစ်'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _PackagingUnitsEditor(
                  rows: _pkgRows,
                  baseUnitName: _unitName,
                  english: english,
                  addButtonKey: const Key('create_add_packaging_unit_button'),
                  onAdd: () => setState(() {
                    _pkgRows.add(_PackagingUnitRowControllers());
                    _variantError = null;
                  }),
                  onRemove: (i) => setState(() {
                    _pkgRows.removeAt(i).dispose();
                    _variantError = null;
                  }),
                  onChanged: () => setState(() => _variantError = null),
                ),
                if (!_hasVariants) ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('create_product_stock_field'),
                    controller: _stockController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: english
                          ? 'Opening stock ($_unitName)'
                          : 'စတင်လက်ကျန် အရေအတွက် ($_unitName)',
                      hintText: english
                          ? 'Enter starting quantity'
                          : 'လက်ရှိဆိုင်ထဲရှိ အရေအတွက်',
                    ),
                  ),
                ],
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
                  TextFormField(
                    key: const Key('create_product_retail_field'),
                    controller: _retailController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: english
                          ? 'Retail price / $_unitName (MMK) *'
                          : '၁ $_unitName လက်လီရောင်းဈေး (ကျပ်) *',
                    ),
                    validator: (v) {
                      final val = int.tryParse(v?.trim() ?? '');
                      if (val == null || val < 0) return 'ဈေးမှန်ထည့်ပါ';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('create_product_wholesale_field'),
                    controller: _wholesaleController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: english
                          ? 'Wholesale price / $_unitName (MMK)'
                          : '၁ $_unitName လက်ကားဈေး (ကျပ်)',
                      hintText: english ? 'Optional' : 'မထည့်လည်းရ',
                    ),
                  ),
                  if (widget.canEditCost) ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      key: const Key('create_product_cost_field'),
                      controller: _costController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: english
                            ? 'Cost price / $_unitName (MMK)'
                            : '၁ $_unitName အရင်းဈေး (ကျပ်)',
                        hintText: english
                            ? 'Used to calculate profit & COGS'
                            : 'အမြတ်နှင့် COGS တွက်ချက်ရန်',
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
                            labelText: english ? 'Barcode' : 'ဘားကုဒ်',
                            hintText: english ? 'Optional' : 'မထည့်လည်းရ',
                            suffixIcon: IconButton(
                              tooltip: tr('EAN-13 Barcode ထုတ်ရန်'),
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
                          decoration: InputDecoration(
                            labelText: english ? 'SKU code' : 'SKU ကုဒ်',
                            hintText: english
                                ? 'Auto if blank'
                                : 'အလိုအလျောက်',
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
                                  decoration: InputDecoration(
                                    labelText: tr('အရောင်'),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_size_field_$i'),
                                  controller: r.size,
                                  decoration: InputDecoration(
                                    labelText: tr('ဆိုဒ်'),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_flavor_field_$i'),
                                  controller: r.flavor,
                                  decoration: InputDecoration(
                                    labelText: tr('အရသာ'),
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
                                  decoration: InputDecoration(
                                    labelText: english
                                        ? 'Retail price (MMK) *'
                                        : 'လက်လီရောင်းဈေး (ကျပ်) *',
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
                                  decoration: InputDecoration(
                                    labelText: english
                                        ? 'Wholesale (MMK)'
                                        : 'လက်ကားဈေး (ကျပ်)',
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
                                  decoration: InputDecoration(
                                    labelText: english
                                        ? 'Opening stock ($_unitName)'
                                        : 'စတင်လက်ကျန် ($_unitName)',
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
                        decoration: InputDecoration(
                          labelText: tr('မူရင်း Color'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseSizeController,
                        decoration: InputDecoration(
                          labelText: tr('မူရင်း Size'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseFlavorController,
                        decoration: InputDecoration(
                          labelText: tr('မူရင်း Flavor'),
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
                      decoration: InputDecoration(
                        labelText: tr('အရောင်'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_size_field'),
                      controller: _sizeController,
                      decoration: InputDecoration(
                        labelText: tr('ဆိုဒ်'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_flavor_field'),
                      controller: _flavorController,
                      decoration: InputDecoration(
                        labelText: tr('အရသာ'),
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
                      decoration: InputDecoration(
                        labelText: tr('လက်လီဈေး *'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_wholesale_field'),
                      controller: _wholesaleController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: tr('လက်ကားဈေး')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_stock_field'),
                      controller: _stockController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr('ကနဦး Stock'),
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

class _EditProductDialog extends ConsumerStatefulWidget {
  const _EditProductDialog({
    required this.product,
    required this.canEditCost,
  });

  final Product product;
  final bool canEditCost;

  @override
  ConsumerState<_EditProductDialog> createState() => _EditProductDialogState();
}

class _EditProductDialogState extends ConsumerState<_EditProductDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _retailController;
  late final TextEditingController _wholesaleController;
  late final TextEditingController _costController;
  late final TextEditingController _thresholdController;
  final Set<String> _extraUnits = {};
  final List<_PackagingUnitRowControllers> _pkgRows = [];
  late String _unitName;
  String? _categoryId;
  String? _photoBase64;
  bool _photoChanged = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final baseUnit = p.defaultUnit;
    _tabController = TabController(length: 3, vsync: this);
    _nameController = TextEditingController(text: p.name);
    _skuController = TextEditingController(text: p.sku);
    _barcodeController = TextEditingController(text: p.barcodes.join(', '));
    _retailController = TextEditingController(
      text: baseUnit.retailPrice.toString(),
    );
    _wholesaleController = TextEditingController(
      text: baseUnit.wholesalePrice.toString(),
    );
    _costController = TextEditingController(text: p.costPrice.toString());
    _thresholdController = TextEditingController(
      text: formatQty(p.lowStockThreshold),
    );
    _unitName = p.baseUnitName.trim().isEmpty ? 'ခု' : p.baseUnitName.trim();
    _categoryId = p.categoryId;
    _photoBase64 = p.photoBase64;
    for (final u in p.secondaryUnits) {
      _pkgRows.add(
        _PackagingUnitRowControllers(
          id: u.id,
          unitName: u.unitName,
          conversion: formatQty(u.conversionToBase),
          price: u.retailPrice > 0 ? u.retailPrice.toString() : '',
        ),
      );
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _retailController.dispose();
    _wholesaleController.dispose();
    _costController.dispose();
    _thresholdController.dispose();
    for (final r in _pkgRows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _createUnit() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameInputDialog(
        title: 'ယူနစ်အသစ် ဖန်တီးရန်',
        label: 'ယူနစ်အမည် (ဥပမာ - ဘူး၊ ထုပ်၊ ခု)',
        fieldKey: Key('edit_new_unit_name_field'),
        confirmKey: Key('edit_confirm_new_unit_button'),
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
        fieldKey: Key('edit_new_category_name_field'),
        confirmKey: Key('edit_confirm_new_category_button'),
      ),
    );
    if (name == null || !mounted) return;
    final result = await ref
        .read(catalogNotifierProvider.notifier)
        .createCategory(name);
    if (!mounted) return;
    if (result.error != null) {
      setState(() => _errorText = result.error);
      return;
    }
    setState(() => _categoryId = result.category!.id);
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await pickProductPhoto();
      if (picked != null && mounted) {
        setState(() {
          _photoBase64 = picked;
          _photoChanged = true;
          _errorText = null;
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _errorText = 'ပုံဖိုင်ကို ဖတ်၍မရပါ။');
      }
    }
  }

  void _submit() {
    final english = ref.read(appLanguageProvider) == AppLanguage.en;
    final name = _nameController.text.trim();
    final sku = _skuController.text.trim();
    if (name.isEmpty) {
      _tabController.animateTo(0);
      setState(
        () => _errorText = english
            ? 'Enter a product name.'
            : 'ပစ္စည်းအမည် ထည့်သွင်းပါ။',
      );
      return;
    }
    if (sku.isEmpty) {
      _tabController.animateTo(0);
      setState(
        () => _errorText = english ? 'Enter a SKU.' : 'SKU ထည့်သွင်းပါ။',
      );
      return;
    }

    final retail = int.tryParse(_retailController.text.trim());
    if (retail == null || retail < 0) {
      _tabController.animateTo(1);
      setState(
        () => _errorText = english
            ? 'Enter a valid retail price.'
            : 'လက်လီဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။',
      );
      return;
    }
    final wholesaleText = _wholesaleController.text.trim();
    final wholesale = wholesaleText.isEmpty
        ? retail
        : int.tryParse(wholesaleText);
    if (wholesale == null || wholesale < 0) {
      _tabController.animateTo(1);
      setState(
        () => _errorText = english
            ? 'Enter a valid wholesale price.'
            : 'လက်ကားဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။',
      );
      return;
    }

    int? cost;
    if (widget.canEditCost) {
      cost = int.tryParse(_costController.text.trim());
      if (cost == null || cost < 0) {
        _tabController.animateTo(1);
        setState(
          () => _errorText = english
              ? 'Enter a valid cost price.'
              : 'အရင်းဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။',
        );
        return;
      }
    }

    final threshold = double.tryParse(_thresholdController.text.trim());
    if (threshold == null || threshold < 0) {
      _tabController.animateTo(1);
      setState(
        () => _errorText = english
            ? 'Enter a valid low-stock threshold.'
            : 'Stock သတိပေးအဆင့် မှန်ကန်စွာ ထည့်သွင်းပါ။',
      );
      return;
    }

    final barcodes = _barcodeController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final pkgUnits = <PackagingUnitInput>[];
    for (final r in _pkgRows) {
      final uName = r.unitName.text.trim();
      final conv = double.tryParse(r.conversion.text.trim()) ?? 0;
      if (uName.isEmpty && conv == 0) continue;
      if (uName.isEmpty ||
          uName.toLowerCase() == _unitName.trim().toLowerCase()) {
        _tabController.animateTo(1);
        setState(
          () => _errorText = english
              ? 'Bulk unit name must differ from base unit ($_unitName).'
              : 'ဖာ/ကတ် ယူနစ်အမည်သည် လက်လီယူနစ် ($_unitName) နှင့် မတူရပါ။',
        );
        return;
      }
      if (conv <= 1) {
        _tabController.animateTo(1);
        setState(
          () => _errorText = english
              ? 'Qty per $uName must be greater than 1.'
              : '၁ $uName တွင် ပါဝင်သော $_unitName အရေအတွက်သည် ၁ ထက် ကြီးရပါမည်။',
        );
        return;
      }
      final priceText = r.price.text.trim();
      final price = priceText.isEmpty ? null : int.tryParse(priceText);
      pkgUnits.add(
        PackagingUnitInput(
          id: r.id,
          unitName: uName,
          conversionToBase: conv,
          retailPrice: price,
          wholesalePrice: price,
        ),
      );
    }

    Navigator.of(context).pop(
      UpdateProductInput(
        productId: widget.product.id,
        name: name,
        sku: sku,
        baseUnitName: _unitName,
        retailPrice: retail,
        wholesalePrice: wholesale,
        costPrice: cost,
        categoryId: _categoryId,
        barcodes: barcodes,
        lowStockThreshold: threshold,
        photoBase64: _photoBase64,
        updatePhoto: _photoChanged,
        extraUnits: pkgUnits,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final catalog = ref.watch(catalogNotifierProvider);
    final categories = catalog.categories;
    final validCategoryId =
        categories.any((c) => c.id == _categoryId) ? _categoryId : null;
    final unitOptions = <String>{
      ..._defaultUnitPresets,
      _unitName,
      ...catalog.products
          .map((p) => p.baseUnitName.trim())
          .where((u) => u.isNotEmpty),
      ..._extraUnits,
    }.toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
              child: Row(
                children: [
                  const Icon(Icons.edit_outlined, color: PosColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english ? 'Edit Product' : 'ပစ္စည်းအချက်အလက် ပြင်ဆင်ရန်',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.product.sku,
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: PosColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: PosShadows.card,
                ),
                indicatorPadding: const EdgeInsets.all(4),
                labelColor: PosColors.primaryDark,
                unselectedLabelColor: PosColors.textSecondary,
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                tabs: [
                  Tab(
                    key: const Key('edit_product_tab_basic'),
                    text: english ? 'Basic' : 'အခြေခံ',
                  ),
                  Tab(
                    key: const Key('edit_product_tab_pricing'),
                    text: english ? 'Price & Stock' : 'ဈေးနှုန်း & Stock',
                  ),
                  Tab(
                    key: const Key('edit_product_tab_log'),
                    text: english ? 'Log' : 'မှတ်တမ်း',
                  ),
                ],
              ),
            ),
            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PosColors.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: PosColors.danger,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            ProductPhoto(
                              photoBase64: _photoBase64,
                              size: 64,
                              radius: 12,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _pickPhoto,
                                    icon: const Icon(
                                      Icons.photo_library_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('ပုံရွေးမည်'),
                                  ),
                                  if (_photoBase64 != null)
                                    TextButton.icon(
                                      onPressed: () => setState(() {
                                        _photoBase64 = null;
                                        _photoChanged = true;
                                      }),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 16,
                                      ),
                                      label: const Text('ပုံဖယ်မည်'),
                                      style: TextButton.styleFrom(
                                        foregroundColor: PosColors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          key: const Key('edit_product_name_field'),
                          controller: _nameController,
                          decoration: InputDecoration(
                            labelText: english
                                ? 'Product name *'
                                : 'ပစ္စည်းအမည် *',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('edit_product_sku_field'),
                          controller: _skuController,
                          decoration: InputDecoration(
                            labelText: english ? 'SKU *' : 'SKU ကုဒ် *',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String?>(
                                key: ValueKey(
                                  'edit_cat_${validCategoryId}_${categories.length}',
                                ),
                                initialValue: validCategoryId,
                                isExpanded: true,
                                menuMaxHeight: 280,
                                borderRadius: BorderRadius.circular(12),
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                ),
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Category'
                                      : 'အမျိုးအစား',
                                  prefixIcon: const Icon(
                                    Icons.category_outlined,
                                    size: 20,
                                  ),
                                ),
                                items: [
                                  DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text(
                                      english ? 'Uncategorized' : 'မသတ်မှတ်ပါ',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  ...categories.map(
                                    (c) => DropdownMenuItem<String?>(
                                      value: c.id,
                                      child: Text(
                                        c.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _categoryId = v),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 48,
                              child: IconButton.outlined(
                                tooltip: english
                                    ? 'New category'
                                    : 'အမျိုးအစားအသစ်',
                                onPressed: _createCategory,
                                icon: const Icon(Icons.add),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('edit_unit_$_unitName'),
                                initialValue: _unitName,
                                isExpanded: true,
                                menuMaxHeight: 280,
                                borderRadius: BorderRadius.circular(12),
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                ),
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Base retail unit *'
                                      : 'လက်လီရောင်းသည့် အခြေခံယူနစ် *',
                                  prefixIcon: const Icon(
                                    Icons.straighten_outlined,
                                    size: 20,
                                  ),
                                ),
                                items: unitOptions
                                    .map(
                                      (u) => DropdownMenuItem<String>(
                                        value: u,
                                        child: Text(
                                          u,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _unitName = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 48,
                              child: IconButton.outlined(
                                tooltip: english ? 'New unit' : 'ယူနစ်အသစ်',
                                onPressed: _createUnit,
                                icon: const Icon(Icons.add),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('edit_product_barcode_field'),
                          controller: _barcodeController,
                          decoration: InputDecoration(
                            labelText: english ? 'Barcodes' : 'ဘားကုဒ်များ',
                            hintText: english
                                ? 'Separate multiple with commas'
                                : 'ကော်မာခံပြီး အများအပြားထည့်နိုင်',
                          ),
                        ),
                      ],
                    ),
                  ),
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: PosColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.inventory_2_outlined,
                                color: PosColors.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Current stock: ${formatQty(widget.product.stockOnHand)} ${widget.product.baseUnitName}'
                                      : 'လက်ရှိလက်ကျန်: ${formatQty(widget.product.stockOnHand)} ${widget.product.baseUnitName}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          key: const Key('edit_product_retail_field'),
                          controller: _retailController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: english
                                ? 'Retail price / $_unitName (MMK) *'
                                : '၁ $_unitName လက်လီရောင်းဈေး (ကျပ်) *',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('edit_product_wholesale_field'),
                          controller: _wholesaleController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: english
                                ? 'Wholesale price / $_unitName (MMK)'
                                : '၁ $_unitName လက်ကားဈေး (ကျပ်)',
                          ),
                        ),
                        if (widget.canEditCost) ...[
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('edit_product_cost_field'),
                            controller: _costController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Cost price / $_unitName (MMK)'
                                  : '၁ $_unitName အရင်းဈေး (ကျပ်)',
                              helperText: english
                                  ? 'Used to calculate profit & COGS'
                                  : 'အမြတ်နှင့် COGS တွက်ချက်ရာတွင် အသုံးပြုသည်',
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('edit_product_threshold_field'),
                          controller: _thresholdController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: english
                                ? 'Low-stock alert threshold ($_unitName)'
                                : 'Stock နည်းသတိပေးအဆင့် ($_unitName)',
                            helperText: english
                                ? 'Warn when stock drops below this number'
                                : 'ဤအရေအတွက်အောက် ရောက်လျှင် သတိပေးပါမည်',
                          ),
                        ),
                        const SizedBox(height: 14),
                        _PackagingUnitsEditor(
                          rows: _pkgRows,
                          baseUnitName: _unitName,
                          english: english,
                          addButtonKey: const Key(
                            'edit_add_packaging_unit_button',
                          ),
                          onAdd: () => setState(() {
                            _pkgRows.add(_PackagingUnitRowControllers());
                            _errorText = null;
                          }),
                          onRemove: (i) => setState(() {
                            _pkgRows.removeAt(i).dispose();
                            _errorText = null;
                          }),
                          onChanged: () => setState(() => _errorText = null),
                        ),
                      ],
                    ),
                  ),
                  _ProductLogContent(
                    productId: widget.product.id,
                    sku: widget.product.sku,
                    english: english,
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('edit_product_save_button'),
                    onPressed: _submit,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('သိမ်းဆည်းမည်'),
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

class _ProductLogDialog extends ConsumerWidget {
  const _ProductLogDialog({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
              child: Row(
                children: [
                  const Icon(Icons.history, color: PosColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${item.sku} • ${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Expanded(
              child: _ProductLogContent(
                productId: item.productId,
                sku: item.sku,
                english: english,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductLogContent extends ConsumerStatefulWidget {
  const _ProductLogContent({
    required this.productId,
    required this.sku,
    required this.english,
  });

  final String productId;
  final String sku;
  final bool english;

  @override
  ConsumerState<_ProductLogContent> createState() => _ProductLogContentState();
}

class _ProductLogContentState extends ConsumerState<_ProductLogContent> {
  late Future<ProductLogBundle> _future;
  int _selectedSegment = 0;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<ProductLogBundle> _load() {
    return ref
        .read(inventoryNotifierProvider.notifier)
        .fetchProductLog(productId: widget.productId, sku: widget.sku);
  }

  @override
  Widget build(BuildContext context) {
    final roleCanViewCost = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canViewCostAndProfit ?? false,
      ),
    );
    final profitUnlockedBy = ref.watch(
      inventoryNotifierProvider.select((s) => s.profitUnlockedByManagerName),
    );
    final canViewCost = roleCanViewCost || profitUnlockedBy != null;

    return FutureBuilder<ProductLogBundle>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final bundle = snapshot.data ?? const ProductLogBundle();
        final movements = bundle.movements;
        final audits = bundle.auditLogs;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        key: const Key('product_log_tab_movements'),
                        label: Text(
                          widget.english
                              ? 'Stock Movements (${movements.length})'
                              : 'Stock လှုပ်ရှားမှု (${movements.length})',
                        ),
                        selected: _selectedSegment == 0,
                        onSelected: (_) => setState(() => _selectedSegment = 0),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('product_log_tab_edits'),
                        label: Text(
                          widget.english
                              ? 'Edit / Audit Log (${audits.length})'
                              : 'ပြင်ဆင်မှု မှတ်တမ်း (${audits.length})',
                        ),
                        selected: _selectedSegment == 1,
                        onSelected: (_) => setState(() => _selectedSegment = 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: _selectedSegment == 0
                  ? (movements.isEmpty
                        ? Center(
                            child: Text(
                              widget.english
                                  ? 'No stock movements for this product yet.'
                                  : 'ဤပစ္စည်းအတွက် Stock လှုပ်ရှားမှု မှတ်တမ်း မရှိသေးပါ။',
                              style: const TextStyle(
                                color: PosColors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: movements.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) => _StockMovementTile(
                              movement: movements[i],
                              english: widget.english,
                            ),
                          ))
                  : (audits.isEmpty
                        ? Center(
                            child: Text(
                              widget.english
                                  ? 'No edit or audit logs for this product yet.'
                                  : 'ဤပစ္စည်းအတွက် ပြင်ဆင်မှု မှတ်တမ်း မရှိသေးပါ။',
                              style: const TextStyle(
                                color: PosColors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: audits.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) => _ProductAuditLogTile(
                              log: audits[i],
                              english: widget.english,
                              canViewCost: canViewCost,
                            ),
                          )),
            ),
          ],
        );
      },
    );
  }
}

class _ProductAuditLogTile extends StatelessWidget {
  const _ProductAuditLogTile({
    required this.log,
    required this.english,
    required this.canViewCost,
  });

  final AuditLogEntry log;
  final bool english;
  final bool canViewCost;

  (IconData, Color) _actionStyle(AuditActionType action) {
    return switch (action) {
      AuditActionType.productUpdated => (
        Icons.edit_note_rounded,
        PosColors.primary,
      ),
      AuditActionType.productArchived ||
      AuditActionType.productRestored => (
        Icons.archive_outlined,
        PosColors.textSecondary,
      ),
      AuditActionType.productDeleted => (
        Icons.delete_forever_rounded,
        PosColors.danger,
      ),
      AuditActionType.stockAdjusted => (Icons.tune_rounded, PosColors.warning),
      AuditActionType.purchaseOrderCreated ||
      AuditActionType.purchaseStockReceived => (
        Icons.local_shipping_outlined,
        PosColors.success,
      ),
      AuditActionType.saleVoided || AuditActionType.saleRefunded => (
        Icons.undo_rounded,
        PosColors.danger,
      ),
      AuditActionType.barcodeLabelsPrinted => (
        Icons.qr_code_2_rounded,
        PosColors.textSecondary,
      ),
      _ => (Icons.history_rounded, PosColors.primary),
    };
  }

  bool _isCostPart(String part) {
    final lower = part.toLowerCase();
    return part.contains('အရင်းဈေး') || lower.contains('cost');
  }

  Widget _buildDiffChip(String rawPart) {
    final part = rawPart.trim();
    if (!canViewCost && _isCostPart(part)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: PosColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lock_outline,
              size: 12,
              color: PosColors.textMuted,
            ),
            const SizedBox(width: 4),
            Text(
              english ? 'Cost: ••• → •••' : 'အရင်းဈေး: ••• → •••',
              style: const TextStyle(
                fontSize: 11.5,
                color: PosColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    final arrowIdx = part.indexOf('→');
    if (arrowIdx > 0) {
      final beforeFull = part.substring(0, arrowIdx).trim();
      final after = part.substring(arrowIdx + 1).trim();
      final colonIdx = beforeFull.indexOf(':');
      final fieldLabel = colonIdx > 0
          ? beforeFull.substring(0, colonIdx + 1).trim()
          : '';
      final beforeVal = colonIdx > 0
          ? beforeFull.substring(colonIdx + 1).trim()
          : beforeFull;

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: PosColors.border),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            if (fieldLabel.isNotEmpty)
              Text(
                fieldLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
            Text(
              beforeVal,
              style: const TextStyle(
                fontSize: 11.5,
                color: PosColors.textMuted,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            const Icon(
              Icons.arrow_forward_rounded,
              size: 12,
              color: PosColors.textMuted,
            ),
            Text(
              after,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: PosColors.primaryDark,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PosColors.border),
      ),
      child: Text(
        part,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: PosColors.textPrimary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (icon, accentColor) = _actionStyle(log.action);
    final hasReason = log.reason != null && log.reason!.trim().isNotEmpty;
    final hasApprover =
        log.approvedByName != null && log.approvedByName!.trim().isNotEmpty;
    final hasAmount = log.amountMmk != null && log.amountMmk! > 0;

    final dashIdx = log.details.indexOf(' — ');
    final headerSummary = dashIdx > 0
        ? log.details.substring(0, dashIdx).trim()
        : null;
    final diffParts = dashIdx > 0
        ? log.details
              .substring(dashIdx + 3)
              .split(' | ')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : const <String>[];

    return Container(
      key: Key('audit_log_tile_${log.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 14, color: accentColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            log.action.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatDateTime(log.createdAt),
                style: const TextStyle(
                  fontSize: 11,
                  color: PosColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (diffParts.isNotEmpty) ...[
            if (headerSummary != null && headerSummary.isNotEmpty) ...[
              Text(
                headerSummary,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: diffParts.map(_buildDiffChip).toList(),
            ),
          ] else
            Text(
              (!canViewCost && _isCostPart(log.details))
                  ? (english
                        ? 'Cost price updated (hidden)'
                        : 'အရင်းဈေး ပြင်ဆင်ခဲ့သည် (ဖုံးထားသည်)')
                  : log.details,
              style: const TextStyle(
                fontSize: 12.5,
                color: PosColors.textPrimary,
              ),
            ),
          if (hasReason || hasAmount) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (hasAmount)
                  _InfoPill(
                    icon: Icons.payments_outlined,
                    text: formatMmk(log.amountMmk!),
                    color: PosColors.textPrimary,
                  ),
                if (hasReason)
                  _InfoPill(
                    icon: Icons.comment_outlined,
                    text: log.reason!.trim(),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 13,
                    color: PosColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${log.actorName} (${log.actorRole.label})',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: PosColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              if (hasApprover)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 12,
                        color: PosColors.success,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        english
                            ? 'Approved: ${log.approvedByName}'
                            : 'ခွင့်ပြုသူ: ${log.approvedByName}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: PosColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
