import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/purchase_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../local/datasources/local_datasource_interfaces.dart';

class PurchaseRepositoryImpl implements PurchaseRepository {
  PurchaseRepositoryImpl({required PurchaseLocalDataSource localDataSource})
    : _local = localDataSource;

  final PurchaseLocalDataSource _local;

  @override
  Future<List<Supplier>> fetchSuppliers() async {
    return _local.getSuppliers();
  }

  @override
  Future<Supplier> saveSupplier({
    String? id,
    required UserSession session,
    required String name,
    String? phone,
    String? address,
    String? note,
    int paymentTermDays = 0,
  }) async {
    return _local.saveLocalSupplier(
      id: id,
      session: session,
      name: name,
      phone: phone,
      address: address,
      note: note,
      paymentTermDays: paymentTermDays,
    );
  }

  @override
  Future<void> deleteSupplier({
    required UserSession session,
    required String supplierId,
  }) async {
    return _local.deleteLocalSupplier(
      session: session,
      supplierId: supplierId,
    );
  }

  @override
  Future<List<PurchaseOrder>> fetchPurchaseOrders({String? supplierId}) async {
    return _local.getPurchaseOrders(supplierId: supplierId);
  }

  @override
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
  }) async {
    return _local.createLocalPurchaseOrder(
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
  }

  @override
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
  }) async {
    return _local.receiveLocalPurchaseOrder(
      session: session,
      purchaseOrderId: purchaseOrderId,
      items: items,
      paidNow: paidNow,
      paymentMethod: paymentMethod,
      referenceNo: referenceNo,
      note: note,
      deductFromCashDrawer: deductFromCashDrawer,
    );
  }

  @override
  Future<PurchaseOrder> cancelPurchaseOrder({
    required UserSession session,
    required String purchaseOrderId,
    String? reason,
  }) async {
    return _local.cancelLocalPurchaseOrder(
      session: session,
      purchaseOrderId: purchaseOrderId,
      reason: reason,
    );
  }

  @override
  Future<SupplierLedgerEntry> recordSupplierPayment({
    required UserSession session,
    required String supplierId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? purchaseOrderId,
    String? referenceNo,
    String? note,
    bool deductFromCashDrawer = true,
  }) async {
    return _local.recordLocalSupplierPayment(
      session: session,
      supplierId: supplierId,
      amount: amount,
      paymentMethod: paymentMethod,
      purchaseOrderId: purchaseOrderId,
      referenceNo: referenceNo,
      note: note,
      deductFromCashDrawer: deductFromCashDrawer,
    );
  }

  @override
  Future<List<SupplierLedgerEntry>> fetchSupplierLedger({
    String? supplierId,
    int limit = 100,
  }) async {
    return _local.getSupplierLedger(supplierId: supplierId, limit: limit);
  }
}
