import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../../domain/utils/uuid_generator.dart';
import 'auth_provider.dart';
import 'catalog_provider.dart';
import 'di_providers.dart';

class InventoryState {
  const InventoryState({
    this.inventorySnapshot,
    this.dailySummary,
    this.lowStockItems = const [],
    this.auditLogs = const [],
    this.reportDate,
    this.reportEndDate,
    this.profitUnlockedByManagerName,
  });

  final InventorySnapshot? inventorySnapshot;
  final DailySalesSummary? dailySummary;
  final List<LowStockItem> lowStockItems;
  final List<AuditLogEntry> auditLogs;
  final DateTime? reportDate;
  final DateTime? reportEndDate;
  final String? profitUnlockedByManagerName;

  InventoryState copyWith({
    Object? inventorySnapshot = _sentinel,
    Object? dailySummary = _sentinel,
    List<LowStockItem>? lowStockItems,
    List<AuditLogEntry>? auditLogs,
    Object? reportDate = _sentinel,
    Object? reportEndDate = _sentinel,
    Object? profitUnlockedByManagerName = _sentinel,
  }) {
    return InventoryState(
      inventorySnapshot: identical(inventorySnapshot, _sentinel)
          ? this.inventorySnapshot
          : inventorySnapshot as InventorySnapshot?,
      dailySummary: identical(dailySummary, _sentinel)
          ? this.dailySummary
          : dailySummary as DailySalesSummary?,
      lowStockItems: lowStockItems ?? this.lowStockItems,
      auditLogs: auditLogs ?? this.auditLogs,
      reportDate: identical(reportDate, _sentinel)
          ? this.reportDate
          : reportDate as DateTime?,
      reportEndDate: identical(reportEndDate, _sentinel)
          ? this.reportEndDate
          : reportEndDate as DateTime?,
      profitUnlockedByManagerName:
          identical(profitUnlockedByManagerName, _sentinel)
          ? this.profitUnlockedByManagerName
          : profitUnlockedByManagerName as String?,
    );
  }
}

const Object _sentinel = Object();

final inventoryNotifierProvider =
    NotifierProvider<InventoryNotifier, InventoryState>(InventoryNotifier.new);

/// Manages stock snapshots, inventory adjustments, product creation, and daily reports.
class InventoryNotifier extends Notifier<InventoryState> {
  @override
  InventoryState build() => const InventoryState();

  InventoryRepository get _inventoryRepo =>
      ref.read(inventoryRepositoryProvider);

  Future<void> refreshLowStockAlerts({UserSession? session}) async {
    final activeSession = session ?? ref.read(authNotifierProvider).session;
    if (activeSession == null) return;
    final lowStocks = await _inventoryRepo.fetchLowStockItems(
      session: activeSession,
    );
    state = state.copyWith(lowStockItems: lowStocks);
  }

  Future<void> refreshInventory() async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return;
    final results = await Future.wait([
      _inventoryRepo.fetchInventory(session: session),
      _inventoryRepo.fetchLowStockItems(session: session),
    ]);
    await ref
        .read(catalogNotifierProvider.notifier)
        .refreshCatalog(session: session);
    state = state.copyWith(
      inventorySnapshot: results[0] as InventorySnapshot,
      lowStockItems: results[1] as List<LowStockItem>,
    );
  }

  Future<void> refreshReports({
    DateTime? date,
    DateTime? endDate,
    bool clearEndDate = false,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return;
    final targetDate = date ?? state.reportDate;
    final targetEndDate = clearEndDate
        ? null
        : (endDate ?? state.reportEndDate);
    final results = await Future.wait([
      _inventoryRepo.fetchDailySummary(
        session: session,
        date: targetDate,
        endDate: targetEndDate,
      ),
      _inventoryRepo.fetchLowStockItems(session: session),
      ref.read(auditRepositoryProvider).fetchAuditLogs(),
    ]);
    state = state.copyWith(
      dailySummary: results[0] as DailySalesSummary,
      lowStockItems: results[1] as List<LowStockItem>,
      auditLogs: results[2] as List<AuditLogEntry>,
      reportDate: targetDate,
      reportEndDate: targetEndDate,
    );
  }

  Future<void> setReportDate(DateTime date) async {
    await refreshReports(date: date, clearEndDate: true);
  }

  Future<void> setReportRange(DateTime startDate, DateTime endDate) async {
    await refreshReports(date: startDate, endDate: endDate);
  }

  Future<void> unlockProfitWithManagerPin(StaffMember approver) async {
    if (!approver.role.canViewCostAndProfit) {
      throw const PosException(
        'အရင်းဈေးနှင့် အမြတ်အစွန်းကြည့်ရန် Manager/Owner PIN လိုအပ်ပါသည်။',
      );
    }
    final session = ref.read(authNotifierProvider).session;
    state = state.copyWith(profitUnlockedByManagerName: approver.fullName);
    if (session != null) {
      await ref
          .read(auditRepositoryProvider)
          .recordAuditLog(
            AuditLogEntry(
              id: UuidGenerator.v7(),
              action: AuditActionType.costProfitUnlocked,
              actorUserId: session.userId,
              actorName: session.fullName,
              actorRole: session.role,
              approvedByUserId: approver.userId,
              approvedByName: approver.fullName,
              approvedByRole: approver.role,
              details:
                  '${session.fullName} အား ${approver.fullName} PIN ဖြင့် အရင်းဈေး/အမြတ် ကြည့်ခွင့်ပေးခဲ့သည်',
              createdAt: DateTime.now(),
            ),
          );
      await refreshReports();
    }
  }

  void lockProfitView() {
    if (state.profitUnlockedByManagerName != null) {
      state = state.copyWith(profitUnlockedByManagerName: null);
    }
  }

  Future<String?> adjustStock({
    required String productId,
    required StockAdjustmentType movementType,
    required double qtyChange,
    String? note,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    try {
      await ref
          .read(adjustInventoryUseCaseProvider)
          .execute(
            session: session,
            productId: productId,
            movementType: movementType,
            qtyChange: qtyChange,
            note: note,
          );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'Stock ပြင်ဆင်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<String?> createNewProduct(CreateProductInput input) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    try {
      final existingProducts = ref.read(catalogNotifierProvider).products;
      await ref
          .read(createProductUseCaseProvider)
          .execute(
            session: session,
            input: input,
            existingProducts: existingProducts,
          );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'ပစ္စည်းအသစ်ထည့်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<String?> addVariantToProduct({
    required Product baseProduct,
    required ProductVariantDraft variant,
    String? baseProductColor,
    String? baseProductSize,
    String? baseProductFlavor,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    try {
      final existingProducts = ref.read(catalogNotifierProvider).products;
      await ref
          .read(createProductUseCaseProvider)
          .addVariant(
            session: session,
            baseProduct: baseProduct,
            variant: variant,
            existingProducts: existingProducts,
            baseProductColor: baseProductColor,
            baseProductSize: baseProductSize,
            baseProductFlavor: baseProductFlavor,
          );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'Variant ထည့်သွင်းမှု မအောင်မြင်ပါ။';
    }
  }

  Future<String?> updateLowStockThreshold({
    required String productId,
    required double threshold,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    if (!session.role.canManageCatalogAndStock) {
      return 'Stock သတိပေးအဆင့် ပြင်ဆင်ခွင့် မရှိပါ။';
    }
    try {
      await _inventoryRepo.updateLowStockThreshold(
        session: session,
        productId: productId,
        lowStockThreshold: threshold,
      );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'Stock သတိပေးအဆင့် ပြင်ဆင်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<String?> updateCostPrice({
    required String productId,
    required int costPrice,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    if (!session.role.canEditCostPrice) {
      return 'အရင်းဈေး ပြင်ဆင်ရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။';
    }
    try {
      await _inventoryRepo.updateCostPrice(
        session: session,
        productId: productId,
        costPrice: costPrice,
      );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'အရင်းဈေး ပြင်ဆင်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<String?> updateProduct(UpdateProductInput input) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    try {
      final changesSummary = await ref
          .read(catalogRepositoryProvider)
          .updateProduct(session: session, input: input);
      await ref
          .read(auditRepositoryProvider)
          .recordAuditLog(
            AuditLogEntry(
              id: UuidGenerator.v7(),
              action: AuditActionType.productUpdated,
              actorUserId: session.userId,
              actorName: session.fullName,
              actorRole: session.role,
              targetId: input.productId,
              details: changesSummary,
              createdAt: DateTime.now(),
            ),
          );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'ပစ္စည်းအချက်အလက် ပြင်ဆင်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<({Product? product, ProductUnit? unit, String? error})>
  upsertPackagingUnit({
    required Product product,
    required String unitName,
    required double conversionToBase,
    int? retailPrice,
    int? wholesalePrice,
  }) async {
    final trimmed = unitName.trim();
    if (trimmed.isEmpty) {
      return (
        product: null,
        unit: null,
        error: 'ထုပ်ပိုးယူနစ် အမည် ထည့်သွင်းပါ (ဥပမာ - ဖာ၊ ကတ်)။',
      );
    }
    if (trimmed.toLowerCase() == product.baseUnitName.trim().toLowerCase()) {
      return (
        product: null,
        unit: null,
        error: 'အခြေခံလက်လီယူနစ် (${product.baseUnitName}) နှင့် တူနေပါသည်။',
      );
    }
    if (conversionToBase <= 1) {
      return (
        product: null,
        unit: null,
        error: '၁ $trimmed တွင် ပါဝင်သော ${product.baseUnitName} အရေအတွက်သည် ၁ ထက် ကြီးရပါမည်။',
      );
    }

    final base = product.defaultUnit;
    final nextExtras = <PackagingUnitInput>[];
    var replaced = false;
    for (final u in product.secondaryUnits) {
      if (u.unitName.trim().toLowerCase() == trimmed.toLowerCase()) {
        nextExtras.add(
          PackagingUnitInput(
            id: u.id,
            unitName: trimmed,
            conversionToBase: conversionToBase,
            retailPrice: retailPrice,
            wholesalePrice: wholesalePrice,
          ),
        );
        replaced = true;
      } else {
        nextExtras.add(
          PackagingUnitInput(
            id: u.id,
            unitName: u.unitName,
            conversionToBase: u.conversionToBase,
            retailPrice: u.retailPrice,
            wholesalePrice: u.wholesalePrice,
          ),
        );
      }
    }
    if (!replaced) {
      nextExtras.add(
        PackagingUnitInput(
          unitName: trimmed,
          conversionToBase: conversionToBase,
          retailPrice: retailPrice,
          wholesalePrice: wholesalePrice,
        ),
      );
    }

    final err = await updateProduct(
      UpdateProductInput(
        productId: product.id,
        name: product.name,
        sku: product.sku,
        baseUnitName: product.baseUnitName,
        retailPrice: base.retailPrice,
        wholesalePrice: base.wholesalePrice,
        categoryId: product.categoryId,
        barcodes: product.barcodes,
        lowStockThreshold: product.lowStockThreshold,
        extraUnits: nextExtras,
      ),
    );
    if (err != null) {
      return (product: null, unit: null, error: err);
    }
    final refreshed = ref
        .read(catalogNotifierProvider)
        .products
        .cast<Product?>()
        .firstWhere((p) => p?.id == product.id, orElse: () => null);
    final savedUnit = refreshed?.secondaryUnits.cast<ProductUnit?>().firstWhere(
      (u) => u?.unitName.trim().toLowerCase() == trimmed.toLowerCase(),
      orElse: () => null,
    );
    return (product: refreshed, unit: savedUnit, error: null);
  }

  Future<ProductLogBundle> fetchProductLog({
    required String productId,
    required String sku,
  }) async {
    final local = ref.read(posLocalDataSourceProvider);
    final results = await Future.wait([
      local.getStockMovementsForProduct(productId),
      ref.read(auditRepositoryProvider).fetchAuditLogs(limit: 300),
    ]);
    final movements = results[0] as List<StockMovement>;
    final allAudits = results[1] as List<AuditLogEntry>;
    final skuLower = sku.trim().toLowerCase();
    final productAudits = allAudits.where((entry) {
      if (entry.targetId == productId) return true;
      if (skuLower.isNotEmpty &&
          entry.details.toLowerCase().contains(skuLower)) {
        return true;
      }
      return false;
    }).toList();
    return ProductLogBundle(movements: movements, auditLogs: productAudits);
  }

  void reset() {
    state = const InventoryState();
  }
}

class ProductLogBundle {
  const ProductLogBundle({
    this.movements = const [],
    this.auditLogs = const [],
  });

  final List<StockMovement> movements;
  final List<AuditLogEntry> auditLogs;
}
