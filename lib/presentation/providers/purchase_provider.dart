import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/purchase_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/purchase_repository.dart';
import 'auth_provider.dart';
import 'catalog_provider.dart';
import 'di_providers.dart';
import 'inventory_provider.dart';
import 'shift_provider.dart';

class PurchaseState {
  const PurchaseState({
    this.suppliers = const [],
    this.purchaseOrders = const [],
    this.supplierLedger = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<Supplier> suppliers;
  final List<PurchaseOrder> purchaseOrders;
  final List<SupplierLedgerEntry> supplierLedger;
  final bool isLoading;
  final String? errorMessage;

  int get totalPayable =>
      suppliers.fold<int>(0, (sum, s) => sum + s.payableBalance);

  int get indebtedSupplierCount =>
      suppliers.where((s) => s.payableBalance > 0).length;

  int get openPoCount => purchaseOrders.where((po) => po.canReceive).length;

  List<PurchaseOrder> unpaidOrdersForSupplier(String supplierId) =>
      purchaseOrders
          .where((po) => po.supplierId == supplierId && po.balanceDue > 0)
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  List<PurchaseOrder> ordersForSupplier(String supplierId) =>
      purchaseOrders.where((po) => po.supplierId == supplierId).toList();

  List<SupplierLedgerEntry> ledgerForSupplier(String supplierId) =>
      supplierLedger.where((e) => e.supplierId == supplierId).toList();

  int maxOverdueDaysForSupplier(Supplier supplier, {DateTime? now}) {
    var maxDays = 0;
    for (final po in unpaidOrdersForSupplier(supplier.id)) {
      final d = po.overdueDaysForTerm(supplier.paymentTermDays, now: now);
      if (d > maxDays) maxDays = d;
    }
    return maxDays;
  }

  int overdueAmountForSupplier(Supplier supplier, {DateTime? now}) {
    var total = 0;
    for (final po in unpaidOrdersForSupplier(supplier.id)) {
      if (po.overdueDaysForTerm(supplier.paymentTermDays, now: now) > 0) {
        total += po.balanceDue;
      }
    }
    return total;
  }

  int get overduePayableTotal => suppliers.fold<int>(
    0,
    (sum, s) => sum + overdueAmountForSupplier(s),
  );

  int get overdueSupplierCount =>
      suppliers.where((s) => maxOverdueDaysForSupplier(s) > 0).length;

  ({int days0To7, int days8To30, int days31Plus}) get apAgingBuckets {
    var b0 = 0;
    var b8 = 0;
    var b31 = 0;
    for (final po in purchaseOrders) {
      if (po.balanceDue <= 0) continue;
      final age = po.ageDays();
      if (age <= 7) {
        b0 += po.balanceDue;
      } else if (age <= 30) {
        b8 += po.balanceDue;
      } else {
        b31 += po.balanceDue;
      }
    }
    return (days0To7: b0, days8To30: b8, days31Plus: b31);
  }

  PurchaseState copyWith({
    List<Supplier>? suppliers,
    List<PurchaseOrder>? purchaseOrders,
    List<SupplierLedgerEntry>? supplierLedger,
    bool? isLoading,
    Object? errorMessage = _sentinel,
  }) {
    return PurchaseState(
      suppliers: suppliers ?? this.suppliers,
      purchaseOrders: purchaseOrders ?? this.purchaseOrders,
      supplierLedger: supplierLedger ?? this.supplierLedger,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

const Object _sentinel = Object();

final purchaseNotifierProvider =
    NotifierProvider<PurchaseNotifier, PurchaseState>(PurchaseNotifier.new);

/// Manages Suppliers, Purchase Orders (PO), Accounts Payable (AP), and COGS updates.
class PurchaseNotifier extends Notifier<PurchaseState> {
  @override
  PurchaseState build() => const PurchaseState();

  PurchaseRepository get _repo => ref.read(purchaseRepositoryProvider);

  Future<void> refreshPurchases({UserSession? session}) async {
    final activeSession = session ?? ref.read(authNotifierProvider).session;
    if (activeSession == null) return;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final results = await Future.wait([
        _repo.fetchSuppliers(),
        _repo.fetchPurchaseOrders(),
        _repo.fetchSupplierLedger(),
      ]);
      state = state.copyWith(
        suppliers: results[0] as List<Supplier>,
        purchaseOrders: results[1] as List<PurchaseOrder>,
        supplierLedger: results[2] as List<SupplierLedgerEntry>,
        isLoading: false,
      );
    } catch (_) {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<({Supplier? supplier, String? error})> saveSupplier({
    String? id,
    required String name,
    String? phone,
    String? address,
    String? note,
    int paymentTermDays = 0,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return (supplier: null, error: 'အကောင့်ဝင်ထားခြင်း မရှိပါ။');
    }
    try {
      final saved = await _repo.saveSupplier(
        id: id,
        session: session,
        name: name,
        phone: phone,
        address: address,
        note: note,
        paymentTermDays: paymentTermDays,
      );
      await refreshPurchases(session: session);
      return (supplier: saved, error: null);
    } on PosException catch (e) {
      return (supplier: null, error: e.message);
    } catch (_) {
      return (supplier: null, error: 'Supplier သိမ်းဆည်းမှု မအောင်မြင်ပါ။');
    }
  }

  Future<String?> deleteSupplier(String supplierId) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return 'အကောင့်ဝင်ထားခြင်း မရှိပါ။';
    }
    if (!session.role.canDeleteSupplier) {
      return 'Supplier ဖျက်ပိုင်ခွင့် ဆိုင်ပိုင်ရှင် (Owner) တွင်သာ ရှိပါသည်။';
    }
    try {
      await _repo.deleteSupplier(session: session, supplierId: supplierId);
      await refreshPurchases(session: session);
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'Supplier ဖျက်၍ မရပါ။';
    }
  }

  Future<({PurchaseOrder? order, String? error})> createPurchaseOrder({
    required String supplierId,
    required List<CreatePurchaseOrderItemInput> items,
    String? note,
    bool receiveImmediately = false,
    int paidNow = 0,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? referenceNo,
    bool deductFromCashDrawer = true,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return (order: null, error: 'အကောင့်ဝင်ထားခြင်း မရှိပါ။');
    }
    final beforeCosts = receiveImmediately
        ? {
            for (final p in ref.read(catalogNotifierProvider).products)
              p.id: p.costPrice,
          }
        : const <String, int>{};
    try {
      final order = await _repo.createPurchaseOrder(
        session: session,
        supplierId: supplierId,
        items: items,
        note: note,
        receiveImmediately: receiveImmediately,
        paidNow: paidNow,
        paymentMethod: paymentMethod,
        referenceNo: referenceNo,
        deductFromCashDrawer: deductFromCashDrawer,
      );
      await _syncAfterStockOrPayment(
        session: session,
        refreshInventoryAndCatalog: receiveImmediately,
        refreshShift: receiveImmediately && paidNow > 0 && deductFromCashDrawer,
      );
      if (receiveImmediately) {
        final afterById = {
          for (final p in ref.read(catalogNotifierProvider).products) p.id: p,
        };
        final now = DateTime.now();
        final reviewItems = <PriceReviewItem>[];
        for (final item in order.items) {
          final prevCost = beforeCosts[item.productId];
          final updatedProd = afterById[item.productId];
          if (prevCost != null &&
              updatedProd != null &&
              updatedProd.costPrice != prevCost) {
            reviewItems.add(
              PriceReviewItem(
                productId: item.productId,
                previousCostPrice: prevCost,
                newCostPrice: updatedProd.costPrice,
                changedAt: now,
                poNumber: order.poNumber,
              ),
            );
          }
        }
        if (reviewItems.isNotEmpty) {
          await ref
              .read(catalogNotifierProvider.notifier)
              .markProductsForPriceReview(reviewItems);
        }
      }
      return (order: order, error: null);
    } on PosException catch (e) {
      return (order: null, error: e.message);
    } catch (_) {
      return (order: null, error: 'အဝယ်အော်ဒါ (PO) ဖွင့်မှု မအောင်မြင်ပါ။');
    }
  }

  Future<
    ({PurchaseOrder? order, List<CostUpdateSummary> costUpdates, String? error})
  >
  receivePurchaseOrder({
    required String purchaseOrderId,
    required List<ReceivePurchaseItemInput> items,
    required int paidNow,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
    bool deductFromCashDrawer = true,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return (
        order: null,
        costUpdates: const <CostUpdateSummary>[],
        error: 'အကောင့်ဝင်ထားခြင်း မရှိပါ။',
      );
    }
    try {
      final res = await _repo.receivePurchaseOrder(
        session: session,
        purchaseOrderId: purchaseOrderId,
        items: items,
        paidNow: paidNow,
        paymentMethod: paymentMethod,
        referenceNo: referenceNo,
        note: note,
        deductFromCashDrawer: deductFromCashDrawer,
      );
      await _syncAfterStockOrPayment(
        session: session,
        refreshInventoryAndCatalog: true,
        refreshShift: paidNow > 0 && deductFromCashDrawer,
      );
      final now = DateTime.now();
      final reviewItems = [
        for (final c in res.costUpdates)
          if (c.newWeightedCostPrice != c.previousCostPrice)
            PriceReviewItem(
              productId: c.productId,
              previousCostPrice: c.previousCostPrice,
              newCostPrice: c.newWeightedCostPrice,
              changedAt: now,
              poNumber: res.order.poNumber,
            ),
      ];
      if (reviewItems.isNotEmpty) {
        await ref
            .read(catalogNotifierProvider.notifier)
            .markProductsForPriceReview(reviewItems);
      }
      return (order: res.order, costUpdates: res.costUpdates, error: null);
    } on PosException catch (e) {
      return (
        order: null,
        costUpdates: const <CostUpdateSummary>[],
        error: e.message,
      );
    } catch (_) {
      return (
        order: null,
        costUpdates: const <CostUpdateSummary>[],
        error: 'ကုန်အဝင်လက်ခံမှု မအောင်မြင်ပါ။',
      );
    }
  }

  Future<String?> cancelPurchaseOrder({
    required String purchaseOrderId,
    String? reason,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return 'အကောင့်ဝင်ထားခြင်း မရှိပါ။';
    try {
      await _repo.cancelPurchaseOrder(
        session: session,
        purchaseOrderId: purchaseOrderId,
        reason: reason,
      );
      await refreshPurchases(session: session);
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'PO ပယ်ဖျက်မှု မအောင်မြင်ပါ။';
    }
  }

  Future<({SupplierLedgerEntry? entry, String? error})> recordSupplierPayment({
    required String supplierId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? purchaseOrderId,
    String? referenceNo,
    String? note,
    bool deductFromCashDrawer = true,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return (entry: null, error: 'အကောင့်ဝင်ထားခြင်း မရှိပါ။');
    }
    try {
      final entry = await _repo.recordSupplierPayment(
        session: session,
        supplierId: supplierId,
        amount: amount,
        paymentMethod: paymentMethod,
        purchaseOrderId: purchaseOrderId,
        referenceNo: referenceNo,
        note: note,
        deductFromCashDrawer: deductFromCashDrawer,
      );
      await _syncAfterStockOrPayment(
        session: session,
        refreshInventoryAndCatalog: false,
        refreshShift: paymentMethod == PaymentMethod.cash && deductFromCashDrawer,
      );
      return (entry: entry, error: null);
    } on PosException catch (e) {
      return (entry: null, error: e.message);
    } catch (_) {
      return (entry: null, error: 'Supplier ငွေပေးချေမှု မအောင်မြင်ပါ။');
    }
  }

  Future<void> _syncAfterStockOrPayment({
    required UserSession session,
    required bool refreshInventoryAndCatalog,
    required bool refreshShift,
  }) async {
    await refreshPurchases(session: session);
    if (refreshInventoryAndCatalog) {
      await ref.read(inventoryNotifierProvider.notifier).refreshInventory();
    } else {
      await ref
          .read(catalogNotifierProvider.notifier)
          .refreshCatalog(session: session);
    }
    if (refreshShift) {
      await ref
          .read(shiftNotifierProvider.notifier)
          .refreshShiftState(session: session);
    }
  }

  void reset() {
    state = const PurchaseState();
  }
}
