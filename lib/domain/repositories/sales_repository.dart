import '../entities/cart_entities.dart';
import '../entities/pos_enums.dart';
import '../entities/sale_entities.dart';
import '../entities/shop_entities.dart';

abstract class SalesRepository {
  Future<SaleReceipt> submitSale({
    required UserSession session,
    required PriceTier priceTier,
    required String priceListId,
    required List<CartLine> items,
    required int orderDiscount,
    required int taxAmount,
    required int grandTotal,
    required List<PaymentEntry> payments,
    required int tenderedTotal,
    required String receiptId,
    required String idempotencyKey,
    String? customerId,
    String? customerName,
  });

  Future<List<SaleReceipt>> fetchSalesHistory({required UserSession session});

  Future<int> syncPendingSales({required UserSession session});

  Future<SyncBatchResult> syncPendingSalesDetailed({
    required UserSession session,
    bool includeNeedsAttention = false,
  });

  Future<bool> checkConnectivity({required UserSession session});

  Future<SaleReceipt> voidOrRefundSale({
    required UserSession session,
    required String receiptId,
    required SaleStatus targetStatus,
    required String reason,
    required StaffMember approver,
    bool restockItems = true,
    Map<int, double>? partialRefundQtys,
  });
}
