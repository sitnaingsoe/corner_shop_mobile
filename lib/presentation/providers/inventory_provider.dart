import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../../domain/utils/product_import_parser.dart';
import '../../domain/utils/uuid_generator.dart';
import 'auth_provider.dart';
import 'catalog_provider.dart';
import 'di_providers.dart';

class InventoryState {
  const InventoryState({
    this.inventorySnapshot,
    this.dailySummary,
    this.lowStockItems = const [],
    this.expiringItems = const [],
    this.expiryAlertDays = 30,
    this.auditLogs = const [],
    this.reportDate,
    this.reportEndDate,
    this.profitUnlockedByManagerName,
  });

  final InventorySnapshot? inventorySnapshot;
  final DailySalesSummary? dailySummary;
  final List<LowStockItem> lowStockItems;
  final List<ExpiringStockItem> expiringItems;
  final int expiryAlertDays;
  final List<AuditLogEntry> auditLogs;
  final DateTime? reportDate;
  final DateTime? reportEndDate;
  final String? profitUnlockedByManagerName;

  InventoryState copyWith({
    Object? inventorySnapshot = _sentinel,
    Object? dailySummary = _sentinel,
    List<LowStockItem>? lowStockItems,
    List<ExpiringStockItem>? expiringItems,
    int? expiryAlertDays,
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
      expiringItems: expiringItems ?? this.expiringItems,
      expiryAlertDays: expiryAlertDays ?? this.expiryAlertDays,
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
    final results = await Future.wait([
      _inventoryRepo.fetchLowStockItems(session: activeSession),
      _inventoryRepo.fetchExpiringStockItems(
        session: activeSession,
        withinDays: state.expiryAlertDays,
      ),
    ]);
    state = state.copyWith(
      lowStockItems: results[0] as List<LowStockItem>,
      expiringItems: results[1] as List<ExpiringStockItem>,
    );
  }

  Future<void> setExpiryAlertDays(int withinDays) async {
    final normalized = withinDays < 0 ? 0 : withinDays;
    state = state.copyWith(expiryAlertDays: normalized);
    final activeSession = ref.read(authNotifierProvider).session;
    if (activeSession == null) return;
    final expiring = await _inventoryRepo.fetchExpiringStockItems(
      session: activeSession,
      withinDays: normalized,
    );
    state = state.copyWith(expiringItems: expiring);
  }

  Future<void> refreshInventory() async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return;
    final results = await Future.wait([
      _inventoryRepo.fetchInventory(session: session),
      _inventoryRepo.fetchLowStockItems(session: session),
      _inventoryRepo.fetchExpiringStockItems(
        session: session,
        withinDays: state.expiryAlertDays,
      ),
    ]);
    await ref
        .read(catalogNotifierProvider.notifier)
        .refreshCatalog(session: session);
    state = state.copyWith(
      inventorySnapshot: results[0] as InventorySnapshot,
      lowStockItems: results[1] as List<LowStockItem>,
      expiringItems: results[2] as List<ExpiringStockItem>,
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
      _inventoryRepo.fetchExpiringStockItems(
        session: session,
        withinDays: state.expiryAlertDays,
      ),
    ]);
    state = state.copyWith(
      dailySummary: results[0] as DailySalesSummary,
      lowStockItems: results[1] as List<LowStockItem>,
      auditLogs: results[2] as List<AuditLogEntry>,
      expiringItems: results[3] as List<ExpiringStockItem>,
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
    DateTime? expiryDate,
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
            expiryDate: expiryDate,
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

  Future<ProductImportOutcome> importProductsFromRows(
    List<ProductImportRow> rows,
  ) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return const ProductImportOutcome(error: 'အကောင့်ဝင်ရန် လိုအပ်ပါသည်။');
    }
    if (!session.role.canManageCatalogAndStock) {
      return const ProductImportOutcome(
        error: 'ပစ္စည်းထည့်သွင်းခွင့် မရှိပါ။',
      );
    }
    if (rows.isEmpty) {
      return const ProductImportOutcome(error: 'ထည့်သွင်းရန် ပစ္စည်း မရှိပါ။');
    }

    final catalogRepo = ref.read(catalogRepositoryProvider);
    final createUseCase = ref.read(createProductUseCaseProvider);
    final catalogState = ref.read(catalogNotifierProvider);
    final categoryByName = <String, Category>{
      for (final c in catalogState.categories)
        c.name.trim().toLowerCase(): c,
    };
    final existing = List<Product>.from(catalogState.products);
    final failures = <ProductImportFailure>[];
    var imported = 0;
    var autoSeq = existing.length + 1;

    for (final row in rows) {
      try {
        Category? category;
        final catName = row.categoryName?.trim();
        if (catName != null && catName.isNotEmpty) {
          final key = catName.toLowerCase();
          category = categoryByName[key];
          if (category == null) {
            category = await catalogRepo.createCategory(
              session: session,
              name: catName,
            );
            categoryByName[key] = category;
          }
        }

        var sku = row.sku.trim();
        if (sku.isEmpty) {
          while (true) {
            final candidate = 'ITEM-${autoSeq.toString().padLeft(3, '0')}';
            autoSeq++;
            final lower = candidate.toLowerCase();
            final taken = existing.any(
              (p) => p.sku.trim().toLowerCase() == lower,
            );
            if (!taken) {
              sku = candidate;
              break;
            }
          }
        }

        final input = CreateProductInput(
          sku: sku,
          name: row.name,
          baseUnitName: row.baseUnitName,
          retailPrice: row.retailPrice,
          wholesalePrice: row.wholesalePrice,
          costPrice: row.costPrice,
          categoryId: category?.id,
          barcode: row.barcode,
          initialStock: row.initialStock,
          lowStockThreshold: row.lowStockThreshold,
        );
        await createUseCase.execute(
          session: session,
          input: input,
          existingProducts: existing,
        );
        imported++;
        existing.add(
          Product(
            id: 'import-${row.rowNumber}-$imported',
            sku: sku,
            name: row.name,
            categoryId: category?.id,
            baseUnitName: row.baseUnitName,
            barcodes: [
              if (row.barcode?.trim().isNotEmpty ?? false) row.barcode!.trim(),
              sku,
            ],
            stockOnHand: row.initialStock,
            units: const [],
            costPrice: row.costPrice,
            lowStockThreshold: row.lowStockThreshold,
          ),
        );
      } on PosException catch (e) {
        failures.add(
          ProductImportFailure(row.rowNumber, row.name, e.message),
        );
      } catch (_) {
        failures.add(
          ProductImportFailure(
            row.rowNumber,
            row.name,
            'ထည့်သွင်းမှု မအောင်မြင်ပါ။',
          ),
        );
      }
    }

    if (imported > 0) {
      await refreshInventory();
    }
    return ProductImportOutcome(
      importedCount: imported,
      failures: failures,
    );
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
      final previousCost = ref
          .read(catalogNotifierProvider)
          .products
          .cast<Product?>()
          .firstWhere((p) => p?.id == productId, orElse: () => null)
          ?.costPrice;
      await _inventoryRepo.updateCostPrice(
        session: session,
        productId: productId,
        costPrice: costPrice,
      );
      await refreshInventory();
      if (previousCost != null && previousCost != costPrice) {
        await ref
            .read(catalogNotifierProvider.notifier)
            .markProductsForPriceReview([
              PriceReviewItem(
                productId: productId,
                previousCostPrice: previousCost,
                newCostPrice: costPrice,
                changedAt: DateTime.now(),
              ),
            ]);
      }
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'အရင်းဈေး ပြင်ဆင်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<String?> setProductArchived({
    required String productId,
    required String productName,
    required String productSku,
    required bool archived,
    required StaffMember approver,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    try {
      await ref
          .read(catalogRepositoryProvider)
          .setProductArchived(
            session: session,
            productId: productId,
            archived: archived,
            approver: approver,
          );
      await ref
          .read(auditRepositoryProvider)
          .recordAuditLog(
            AuditLogEntry(
              id: UuidGenerator.v7(),
              action: archived
                  ? AuditActionType.productArchived
                  : AuditActionType.productRestored,
              actorUserId: session.userId,
              actorName: session.fullName,
              actorRole: session.role,
              approvedByUserId: approver.userId,
              approvedByName: approver.fullName,
              approvedByRole: approver.role,
              targetId: productId,
              details: archived
                  ? '$productName ($productSku) ကို Archive လုပ်ပြီး POS ရှာဖွေမှုမှ ဖျောက်ထားသည်'
                  : '$productName ($productSku) ကို Archive မှ ပြန်ဖွင့်သည်',
              createdAt: DateTime.now(),
            ),
          );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return archived
          ? 'ပစ္စည်း Archive လုပ်မှု မအောင်မြင်ပါ။'
          : 'ပစ္စည်း ပြန်ဖွင့်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<String?> deleteProductPermanently({
    required String productId,
    required String productName,
    required String productSku,
    required StaffMember approver,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;
    try {
      await ref
          .read(catalogRepositoryProvider)
          .deleteProductPermanently(
            session: session,
            productId: productId,
            approver: approver,
          );
      await ref
          .read(auditRepositoryProvider)
          .recordAuditLog(
            AuditLogEntry(
              id: UuidGenerator.v7(),
              action: AuditActionType.productDeleted,
              actorUserId: session.userId,
              actorName: session.fullName,
              actorRole: session.role,
              approvedByUserId: approver.userId,
              approvedByName: approver.fullName,
              approvedByRole: approver.role,
              targetId: productId,
              details: '$productName ($productSku) ကို အပြီးဖျက်ခဲ့သည်',
              createdAt: DateTime.now(),
            ),
          );
      await refreshInventory();
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'ပစ္စည်း ဖျက်မှု မအောင်မြင်ပါ။';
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
      await ref
          .read(catalogNotifierProvider.notifier)
          .clearPriceReview(input.productId);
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
    String? editingUnitId,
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

    if (editingUnitId != null) {
      final clash = product.secondaryUnits.any(
        (u) =>
            u.id != editingUnitId &&
            u.unitName.trim().toLowerCase() == trimmed.toLowerCase(),
      );
      if (clash) {
        return (
          product: null,
          unit: null,
          error: '"$trimmed" ယူနစ် ရှိပြီးသား ဖြစ်ပါသည်။',
        );
      }
    }

    final base = product.defaultUnit;
    final nextExtras = <PackagingUnitInput>[];
    var replaced = false;
    for (final u in product.secondaryUnits) {
      final isTarget = editingUnitId != null
          ? u.id == editingUnitId
          : u.unitName.trim().toLowerCase() == trimmed.toLowerCase();
      if (isTarget) {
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
      (u) => editingUnitId != null
          ? u?.id == editingUnitId ||
                u?.unitName.trim().toLowerCase() == trimmed.toLowerCase()
          : u?.unitName.trim().toLowerCase() == trimmed.toLowerCase(),
      orElse: () => null,
    );
    return (product: refreshed, unit: savedUnit, error: null);
  }

  Future<({Product? product, String? error})> deletePackagingUnit({
    required Product product,
    required String unitId,
  }) async {
    final target = product.units.cast<ProductUnit?>().firstWhere(
      (u) => u?.id == unitId,
      orElse: () => null,
    );
    if (target == null) {
      return (product: null, error: 'ယူနစ်ကို ရှာမတွေ့ပါ။');
    }
    if (target.isBase) {
      return (
        product: null,
        error: 'အခြေခံလက်လီယူနစ် (${target.unitName}) ကို ဖျက်၍မရပါ။',
      );
    }

    final base = product.defaultUnit;
    final nextExtras = product.secondaryUnits
        .where((u) => u.id != unitId)
        .map(
          (u) => PackagingUnitInput(
            id: u.id,
            unitName: u.unitName,
            conversionToBase: u.conversionToBase,
            retailPrice: u.retailPrice,
            wholesalePrice: u.wholesalePrice,
          ),
        )
        .toList();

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
      return (product: null, error: err);
    }
    final refreshed = ref
        .read(catalogNotifierProvider)
        .products
        .cast<Product?>()
        .firstWhere((p) => p?.id == product.id, orElse: () => null);
    return (product: refreshed, error: null);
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

class ProductImportFailure {
  const ProductImportFailure(this.rowNumber, this.name, this.message);

  final int rowNumber;
  final String name;
  final String message;
}

class ProductImportOutcome {
  const ProductImportOutcome({
    this.importedCount = 0,
    this.failures = const [],
    this.error,
  });

  final int importedCount;
  final List<ProductImportFailure> failures;
  final String? error;

  bool get hasError => error != null;
}

class ProductLogBundle {
  const ProductLogBundle({
    this.movements = const [],
    this.auditLogs = const [],
  });

  final List<StockMovement> movements;
  final List<AuditLogEntry> auditLogs;
}
