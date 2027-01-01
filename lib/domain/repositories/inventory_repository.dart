import '../entities/inventory_entities.dart';
import '../entities/pos_enums.dart';
import '../entities/shop_entities.dart';

abstract class InventoryRepository {
  Future<InventorySnapshot> fetchInventory({required UserSession session});

  Future<void> adjustInventory({
    required UserSession session,
    required String productId,
    required StockAdjustmentType movementType,
    required double qtyChange,
    String? note,
    DateTime? expiryDate,
  });

  Future<void> updateLowStockThreshold({
    required UserSession session,
    required String productId,
    required double lowStockThreshold,
  });

  Future<void> updateCostPrice({
    required UserSession session,
    required String productId,
    required int costPrice,
  });

  Future<DailySalesSummary> fetchDailySummary({
    required UserSession session,
    DateTime? date,
    DateTime? endDate,
  });

  Future<List<LowStockItem>> fetchLowStockItems({required UserSession session});

  Future<List<ExpiringStockItem>> fetchExpiringStockItems({
    required UserSession session,
    int withinDays = 30,
  });
}
