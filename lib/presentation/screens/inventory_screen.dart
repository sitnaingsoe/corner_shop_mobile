import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/account_entities.dart';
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
import '../widgets/expiry_alert_dialog.dart';
import '../widgets/pin_dialogs.dart';
import '../widgets/price_review_dialog.dart';
import '../widgets/product_import_dialog.dart';
import '../widgets/purchase_management_view.dart';
import '../widgets/product_photo.dart';

part 'inventory/adjust_stock_dialog.dart';
part 'inventory/stock_list_widgets.dart';
part 'inventory/packaging_units_editor.dart';
part 'inventory/create_product_dialog.dart';
part 'inventory/add_variant_dialog.dart';
part 'inventory/edit_product_dialog.dart';
part 'inventory/product_log_dialog.dart';
part 'inventory/units_and_categories_dialog.dart';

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
                    label: english ? 'Purchase Orders' : 'အဝယ်အော်ဒါ',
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

  Future<void> _quickAdjustStock(InventoryItem item, double delta) async {
    if (item.qtyOnHand + delta < 0) return;
    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .adjustStock(
          productId: item.productId,
          movementType: StockAdjustmentType.adjustment,
          qtyChange: delta,
          note: 'Quick adjust',
        );
    if (!mounted) return;
    if (err != null) {
      _showMessage(err, isError: true);
    }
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
        expiryDate: result.expiryDate,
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
    final categoriesById = {
      for (final c in ref.watch(
        catalogNotifierProvider.select((c) => c.categories),
      ))
        c.id: c.name,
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
    final expiringItems = ref.watch(
      inventoryNotifierProvider.select((s) => s.expiringItems),
    );
    final expiringCount = expiringItems.length;
    final hasExpired = expiringItems.any((i) => i.isExpired());
    final canViewCost = roleCanViewCost || profitUnlockedBy != null;
    final canEditCost = roleCanViewCost;
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;

    final allItems = snapshot?.items ?? const <InventoryItem>[];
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
                      label: english ? 'Purchase Orders' : 'အဝယ်အော်ဒါ',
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

    final hasPriceReviews =
        canManage &&
        ref.watch(
          catalogNotifierProvider.select((s) => s.priceReviewList.isNotEmpty),
        );
    final alertBanners = <Widget>[
      if (hasPriceReviews) const PriceReviewReminderBanner(),
      if (lowCount > 0 && _filter == _InventoryFilter.all)
        Container(
          key: const Key('inventory_low_stock_banner'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  english
                      ? '$lowCount item(s) low / out of stock'
                      : 'ပစ္စည်း $lowCount မျိုး Stock နည်း/ကုန်နေပါသည်',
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
                onPressed: () =>
                    setState(() => _filter = _InventoryFilter.lowStock),
                child: Text(english ? 'View' : 'ကြည့်မည်'),
              ),
            ],
          ),
        ),
      if (expiringCount > 0 && _filter == _InventoryFilter.all)
        Container(
          key: const Key('inventory_expiry_banner'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: (hasExpired ? PosColors.danger : PosColors.warning)
                .withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: (hasExpired ? PosColors.danger : PosColors.warning)
                  .withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.event_busy_outlined,
                color: hasExpired ? PosColors.danger : PosColors.warning,
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  english
                      ? '$expiringCount batch(es) expired / expiring soon'
                      : 'အသုတ် $expiringCount ခု သက်တမ်းကုန်/ကုန်ခါနီး',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textPrimary,
                  ),
                ),
              ),
              TextButton(
                key: const Key('inventory_view_expiry_button'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => showExpiryAlertDialog(context),
                child: Text(english ? 'View' : 'ကြည့်မည်'),
              ),
            ],
          ),
        ),
    ];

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
                      label: english ? 'Purchase Orders' : 'အဝယ်အော်ဒါ',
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
            color: PosColors.cardOf(context),
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        english ? 'Products & Stock' : 'ကုန်ပစ္စည်းစာရင်း',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                    if (canManage) ...[
                      IconButton(
                        key: const Key('manage_units_categories_button'),
                        tooltip: english
                            ? 'Units & Categories'
                            : 'ယူနစ် / အမျိုးအစား',
                        onPressed: () => showUnitsAndCategoriesDialog(context),
                        icon: Icon(
                          Icons.category_outlined,
                          size: 19,
                          color: PosColors.textPrimaryOf(context),
                        ),
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(
                          backgroundColor: PosColors.surfaceMutedOf(context),
                          side: BorderSide(color: PosColors.borderOf(context)),
                          minimumSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      IconButton(
                        key: const Key('import_products_button'),
                        tooltip: 'CSV / Excel Import',
                        onPressed: () => showProductImportDialog(context),
                        icon: Icon(
                          Icons.upload_file_outlined,
                          size: 19,
                          color: PosColors.textPrimaryOf(context),
                        ),
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(
                          backgroundColor: PosColors.surfaceMutedOf(context),
                          side: BorderSide(color: PosColors.borderOf(context)),
                          minimumSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        key: const Key('add_product_button'),
                        onPressed: () =>
                            _openCreateProductDialog(canEditCost: canEditCost),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: Text(
                          english ? 'New' : 'အသစ်',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                    if (_filter != _InventoryFilter.movements) ...[
                      const SizedBox(width: 6),
                      _StockViewModeToggle(
                        mode: _viewMode,
                        english: english,
                        onChanged: (next) => setState(() => _viewMode = next),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: PosColors.surfaceMutedOf(context),
                    hintText: english ? 'Search...' : 'ရှာဖွေရန်...',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: PosColors.textSecondary,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide(color: PosColors.borderOf(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide(color: PosColors.borderOf(context)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(
                        color: PosColors.primary,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        key: const Key('inv_filter_all'),
                        showCheckmark: false,
                        avatar: Icon(
                          Icons.inventory_2_outlined,
                          size: 16,
                          color: _filter == _InventoryFilter.all
                              ? PosColors.primaryDark
                              : PosColors.textSecondary,
                        ),
                        label: Text(
                          english ? 'All Stock' : 'Stock အားလုံး',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _filter == _InventoryFilter.all
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: _filter == _InventoryFilter.all
                                ? PosColors.primaryDark
                                : PosColors.textPrimary,
                          ),
                        ),
                        selected: _filter == _InventoryFilter.all,
                        selectedColor: PosColors.primaryLightOf(context),
                        backgroundColor: PosColors.cardOf(context),
                        side: BorderSide(
                          color: _filter == _InventoryFilter.all
                              ? PosColors.primary.withValues(alpha: 0.45)
                              : PosColors.borderOf(context),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        onSelected: (_) =>
                            setState(() => _filter = _InventoryFilter.all),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('inv_filter_low'),
                        showCheckmark: false,
                        avatar: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: _filter == _InventoryFilter.lowStock ||
                                  lowCount > 0
                              ? PosColors.warning
                              : PosColors.textSecondary,
                        ),
                        label: Text(
                          english ? 'Low Stock' : 'လက်ကျန်နည်း',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _filter == _InventoryFilter.lowStock
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: _filter == _InventoryFilter.lowStock
                                ? PosColors.warning
                                : PosColors.textPrimary,
                          ),
                        ),
                        selected: _filter == _InventoryFilter.lowStock,
                        selectedColor: PosColors.warning.withValues(
                          alpha: 0.14,
                        ),
                        backgroundColor: PosColors.cardOf(context),
                        side: BorderSide(
                          color: _filter == _InventoryFilter.lowStock
                              ? PosColors.warning.withValues(alpha: 0.5)
                              : PosColors.borderOf(context),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        onSelected: (_) =>
                            setState(() => _filter = _InventoryFilter.lowStock),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('inv_filter_movements'),
                        showCheckmark: false,
                        avatar: Icon(
                          Icons.history_rounded,
                          size: 16,
                          color: _filter == _InventoryFilter.movements
                              ? PosColors.primaryDark
                              : PosColors.textSecondary,
                        ),
                        label: Text(
                          english ? 'Stock History' : 'အဝင်/အထွက်',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _filter == _InventoryFilter.movements
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: _filter == _InventoryFilter.movements
                                ? PosColors.primaryDark
                                : PosColors.textPrimary,
                          ),
                        ),
                        selected: _filter == _InventoryFilter.movements,
                        selectedColor: PosColors.primaryLightOf(context),
                        backgroundColor: PosColors.cardOf(context),
                        side: BorderSide(
                          color: _filter == _InventoryFilter.movements
                              ? PosColors.primary.withValues(alpha: 0.45)
                              : PosColors.borderOf(context),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        onSelected: (_) => setState(
                          () => _filter = _InventoryFilter.movements,
                        ),
                      ),
                      if (archivedCount > 0) ...[
                        const SizedBox(width: 8),
                        ChoiceChip(
                          key: const Key('inv_filter_archived'),
                          showCheckmark: false,
                          avatar: Icon(
                            Icons.archive_outlined,
                            size: 16,
                            color: _filter == _InventoryFilter.archived
                                ? PosColors.primaryDark
                                : PosColors.textSecondary,
                          ),
                          label: Text(
                            english ? 'Archived' : 'Archive လုပ်ထားသည်',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: _filter == _InventoryFilter.archived
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: _filter == _InventoryFilter.archived
                                  ? PosColors.primaryDark
                                  : PosColors.textPrimary,
                            ),
                          ),
                          selected: _filter == _InventoryFilter.archived,
                          selectedColor: PosColors.primaryLightOf(context),
                          backgroundColor: PosColors.cardOf(context),
                          side: BorderSide(
                            color: _filter == _InventoryFilter.archived
                                ? PosColors.primary.withValues(alpha: 0.45)
                                : PosColors.borderOf(context),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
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
                  final hasBanners = alertBanners.isNotEmpty;
                  final bannerOffset = hasBanners ? 1 : 0;
                  final headerOffset = wide ? 1 : 0;
                  return RefreshIndicator(
                    onRefresh: _load,
                    child: items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(12),
                            children: [
                              if (hasBanners) ...[
                                for (var i = 0; i < alertBanners.length; i++) ...[
                                  if (i > 0) const SizedBox(height: 8),
                                  alertBanners[i],
                                ],
                                const SizedBox(height: 16),
                              ],
                              const SizedBox(height: 40),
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
                            itemCount:
                                items.length +
                                bannerOffset +
                                headerOffset +
                                (wide && compact ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (hasBanners && index == 0) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (
                                        var i = 0;
                                        i < alertBanners.length;
                                        i++
                                      ) ...[
                                        if (i > 0) const SizedBox(height: 8),
                                        alertBanners[i],
                                      ],
                                    ],
                                  ),
                                );
                              }
                              final listIndex = index - bannerOffset;
                              if (wide && listIndex == 0) {
                                return _StockTableHeader(
                                  english: english,
                                  canViewCost: canViewCost,
                                  canManage: canManage,
                                  compact: compact,
                                );
                              }
                              if (wide &&
                                  compact &&
                                  listIndex == items.length + 1) {
                                final totalValue = items.fold<int>(
                                  0,
                                  (sum, i) =>
                                      sum + (i.qtyOnHand * i.costPrice).round(),
                                );
                                return _StockTableFooter(
                                  count: items.length,
                                  totalValue: totalValue,
                                  canViewCost: canViewCost,
                                  english: english,
                                );
                              }
                              final itemIndex = listIndex - headerOffset;
                              final item = items[itemIndex];
                              final product = productsById[item.productId];
                              final catId = product?.categoryId;
                              final categoryName = catId == null
                                  ? null
                                  : categoriesById[catId];
                              if (compact) {
                                return _CompactStockRow(
                                  item: item,
                                  categoryName: categoryName,
                                  bulkUnit: product?.preferredPurchaseUnit,
                                  wide: wide,
                                  isFirst: !wide && itemIndex == 0,
                                  isLast:
                                      !wide && itemIndex == items.length - 1,
                                  expanded: _expandedProductIds.contains(
                                    item.productId,
                                  ),
                                  canManage: canManage,
                                  canViewCost: canViewCost,
                                  english: english,
                                  onQuickStep: canManage && !item.isArchived
                                      ? (delta) =>
                                            _quickAdjustStock(item, delta)
                                      : null,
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
