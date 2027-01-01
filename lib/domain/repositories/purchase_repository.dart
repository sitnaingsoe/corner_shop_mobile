import '../entities/pos_enums.dart';
import '../entities/purchase_entities.dart';
import '../entities/shop_entities.dart';

abstract class PurchaseRepository {
  Future<List<Supplier>> fetchSuppliers();

  Future<Supplier> saveSupplier({
    String? id,
    required UserSession session,
    required String name,
    String? phone,
    String? address,
    String? note,
    int paymentTermDays = 0,
  });

  Future<void> deleteSupplier({
    required UserSession session,
    required String supplierId,
  });

  Future<List<PurchaseOrder>> fetchPurchaseOrders({String? supplierId});

  Future<PurchaseOrder> createPurchaseOrder({
    required UserSession session,
    required String supplierId,
    required List<CreatePurchaseOrderItemInput> items,
    String? note,
    bool receiveImmediately = false,
    int paidNow = 0,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? referenceNo,
    bool deductFromCashDrawer = true,
  });

  Future<({PurchaseOrder order, List<CostUpdateSummary> costUpdates})>
  receivePurchaseOrder({
    required UserSession session,
    required String purchaseOrderId,
    required List<ReceivePurchaseItemInput> items,
    required int paidNow,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
    bool deductFromCashDrawer = true,
  });

  Future<PurchaseOrder> cancelPurchaseOrder({
    required UserSession session,
    required String purchaseOrderId,
    String? reason,
  });

  Future<SupplierLedgerEntry> recordSupplierPayment({
    required UserSession session,
    required String supplierId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? purchaseOrderId,
    String? referenceNo,
    String? note,
    bool deductFromCashDrawer = true,
  });

  Future<List<SupplierLedgerEntry>> fetchSupplierLedger({
    String? supplierId,
    int limit = 100,
  });
}
