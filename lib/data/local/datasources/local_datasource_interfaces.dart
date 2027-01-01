import '../../../domain/entities/account_entities.dart';
import '../../../domain/entities/audit_entities.dart';
import '../../../domain/entities/cart_entities.dart';
import '../../../domain/entities/credit_entities.dart';
import '../../../domain/entities/inventory_entities.dart';
import '../../../domain/entities/pos_enums.dart';
import '../../../domain/entities/product_entities.dart';
import '../../../domain/entities/purchase_entities.dart';
import '../../../domain/entities/sale_entities.dart';
import '../../../domain/entities/shift_entities.dart';
import '../../../domain/entities/shop_entities.dart';
import '../pos_local_datasource.dart';

abstract interface class AuditLocalDataSource {
  Future<void> insertAuditLog(AuditLogEntry entry);
  Future<List<AuditLogEntry>> getAuditLogs({int limit = 100});
}

abstract interface class HeldBillsLocalDataSource {
  Future<void> upsertHeldBill(HeldBill bill);
  Future<void> deleteHeldBill(String heldBillId);
  Future<List<HeldBill>> getHeldBills({
    required List<Product> products,
    required List<Customer> customers,
  });
}

abstract interface class CatalogLocalDataSource {
  Future<void> replaceCatalog({
    List<PriceListInfo>? priceLists,
    List<Category>? categories,
    List<Product>? products,
    List<Customer>? customers,
  });
  Future<List<PriceListInfo>> getPriceLists();
  Future<List<Category>> getCategories();
  Future<void> upsertCategory(Category category);
  Future<void> deleteCategory(String categoryId);
  Future<List<String>> getUnitsForBusinessType(StoreBusinessType businessType);
  Future<void> createShopUnit({
    required StoreBusinessType businessType,
    required String name,
  });
  Future<void> deleteShopUnit({
    required StoreBusinessType businessType,
    required String name,
  });
  Future<void> restoreDefaultShopUnits(StoreBusinessType businessType);
  Future<List<Product>> getProducts();
  Future<List<Product>> getAllProducts();
  Future<void> setProductArchived(
    String productId, {
    required bool archived,
  });
  Future<void> deleteProductLocalPermanently(String productId);
  Future<void> updateProductPhoto(String productId, String? photoBase64);
  Future<String> updateLocalProduct(UpdateProductInput input);
  Future<void> createLocalProduct(CreateProductInput input);
  Future<void> addVariantToLocalProduct({
    required String baseProductId,
    required ProductVariantDraft variant,
    String? baseProductColor,
    String? baseProductSize,
    String? baseProductFlavor,
  });
  Future<Product> addBarcodeToLocalProduct({
    required String productId,
    required String barcode,
  });
  Future<List<Customer>> getCustomers();
  Future<void> upsertCustomer(Customer c);
}

abstract interface class InventoryLocalDataSource {
  Future<List<StockMovement>> getStockMovementsForProduct(
    String productId, {
    int limit = 200,
  });
  Future<void> adjustLocalStock({
    required UserSession session,
    required String productId,
    required StockAdjustmentType movementType,
    required double qtyChange,
    String? note,
    DateTime? expiryDate,
    SyncStatus syncStatus = SyncStatus.synced,
  });
  Future<void> updateLowStockThreshold(
    String productId,
    double threshold,
  );
  Future<InventorySnapshot> getInventorySnapshot();
  Future<List<LowStockItem>> getLocalLowStockItems(String counterId);
  Future<List<ExpiringStockItem>> getLocalExpiringStockItems({
    int withinDays = 30,
  });
  Future<void> updateProductCostPrice(String productId, int costPrice);
  Future<DailySalesSummary> getLocalDailySummary({
    DateTime? date,
    DateTime? endDate,
  });
}

abstract interface class CreditLocalDataSource {
  Future<List<Customer>> getCustomers();
  Future<void> upsertCustomer(Customer c);
  Future<Customer> createLocalCustomer({
    required String name,
    String? phone,
    required int creditLimit,
  });
  Future<void> deleteLocalCustomer({
    required UserSession session,
    required String customerId,
  });
  Future<CreditLedgerEntry> recordCreditRepayment({
    required UserSession session,
    required String customerId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
  });
  Future<List<CreditLedgerEntry>> getCreditLedger({
    String? customerId,
    int limit = 100,
  });
}

abstract interface class SalesLocalDataSource {
  Future<SaleReceipt> recordLocalSale({
    required UserSession session,
    required PriceTier priceTier,
    required String priceListId,
    required List<CartLine> items,
    required int orderDiscount,
    required int taxAmount,
    required int grandTotal,
    required List<PaymentEntry> payments,
    required int tenderedTotal,
    String? receiptId,
    required String idempotencyKey,
    String? customerId,
    String? customerName,
    SyncStatus syncStatus = SyncStatus.pending,
    SaleReceipt? serverOverride,
  });
  Future<void> cacheServerSales(
    List<SaleReceipt> sales, {
    required String branchId,
  });
  Future<List<SaleReceipt>> getSalesHistory();
  Future<List<PendingSaleRecord>> getPendingSales({
    bool includeNeedsAttention = false,
  });
  Future<void> markSaleSynced(String localId, SaleReceipt serverReceipt);
  Future<void> markSaleIdSynced(String localId);
  Future<void> markSaleNeedsAttention(
    String localId,
    String errorMessage,
  );
  Future<SaleReceipt?> updateLocalSaleDelivery({
    required String saleId,
    DeliveryStatus? deliveryStatus,
    String? deliveryAddress,
    DateTime? deliveryDate,
    int? deliveryFee,
  });
  Future<DailySalesSummary> getLocalDailySummary({
    DateTime? date,
    DateTime? endDate,
  });
  Future<SaleReceipt> voidOrRefundLocalSale({
    required UserSession session,
    required String receiptId,
    required SaleStatus targetStatus,
    required String reason,
    required StaffMember approver,
    bool restockItems = true,
    Map<int, double>? partialRefundQtys,
  });
}

abstract interface class ShiftLocalDataSource {
  Future<ShiftRecord?> getOpenShift(String counterId);
  Future<List<ShiftRecord>> getShiftHistory({
    required String counterId,
    int limit = 30,
  });
  Future<List<CashDrawerMovement>> getCashMovementsForShift(
    String shiftId,
  );
  Future<ShiftRecord> openLocalShift({
    required UserSession session,
    required int openingCash,
    String? note,
  });
  Future<CashDrawerMovement> recordCashDrawerMovement({
    required UserSession session,
    required String shiftId,
    required CashMovementType type,
    required int amount,
    required String reason,
    String? note,
  });
  Future<ShiftReportSummary> buildShiftReport(ShiftRecord shift);
  Future<ShiftReportSummary> closeLocalShift({
    required UserSession session,
    required String shiftId,
    required int actualCash,
    String? note,
  });
}

abstract interface class PurchaseLocalDataSource {
  Future<List<Supplier>> getSuppliers();
  Future<Supplier> saveLocalSupplier({
    String? id,
    required UserSession session,
    required String name,
    String? phone,
    String? address,
    String? note,
    int paymentTermDays = 0,
  });
  Future<void> deleteLocalSupplier({
    required UserSession session,
    required String supplierId,
  });
  Future<List<PurchaseOrder>> getPurchaseOrders({String? supplierId});
  Future<PurchaseOrder> createLocalPurchaseOrder({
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
  receiveLocalPurchaseOrder({
    required UserSession session,
    required String purchaseOrderId,
    required List<ReceivePurchaseItemInput> items,
    required int paidNow,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
    bool deductFromCashDrawer = true,
  });
  Future<PurchaseOrder> cancelLocalPurchaseOrder({
    required UserSession session,
    required String purchaseOrderId,
    String? reason,
  });
  Future<SupplierLedgerEntry> recordLocalSupplierPayment({
    required UserSession session,
    required String supplierId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? purchaseOrderId,
    String? referenceNo,
    String? note,
    bool deductFromCashDrawer = true,
  });
  Future<List<SupplierLedgerEntry>> getSupplierLedger({
    String? supplierId,
    int limit = 100,
  });
}
