import 'pos_enums.dart';
import 'product_entities.dart';

class InventoryItem {
  const InventoryItem({
    required this.productId,
    required this.sku,
    required this.name,
    required this.baseUnitName,
    required this.qtyOnHand,
    required this.lowStockThreshold,
    this.costPrice = 0,
    this.barcodes = const [],
    this.variant,
    this.photoBase64,
    this.archivedAt,
  });

  final String productId;
  final String sku;
  final String name;
  final String baseUnitName;
  final double qtyOnHand;
  final double lowStockThreshold;
  final int costPrice;
  final List<String> barcodes;
  final ProductVariantInfo? variant;
  final String? photoBase64;

  /// Set when the product is archived.
  final DateTime? archivedAt;

  bool get isArchived => archivedAt != null;

  bool get isLowStock => !isArchived && qtyOnHand <= lowStockThreshold;
  bool get isOutOfStock => !isArchived && qtyOnHand <= 0;
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.productName,
    required this.sku,
    required this.baseUnitName,
    required this.movementType,
    required this.qtyChange,
    required this.balanceAfter,
    required this.createdBy,
    required this.createdAt,
    this.note,
    this.syncStatus = SyncStatus.synced,
  });

  final String id;
  final String productName;
  final String sku;
  final String baseUnitName;
  final String movementType;
  final double qtyChange;
  final double balanceAfter;
  final String? note;
  final String createdBy;
  final DateTime createdAt;
  final SyncStatus syncStatus;
}

class InventorySnapshot {
  const InventorySnapshot({required this.items, required this.recentMovements});

  final List<InventoryItem> items;
  final List<StockMovement> recentMovements;
}

class TopSellingProduct {
  const TopSellingProduct({
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.qtySold,
    required this.revenueAmount,
    this.costAmount = 0,
  });

  final String productId;
  final String productName;
  final String unitName;
  final double qtySold;
  final int revenueAmount;
  final int costAmount;

  int get profitAmount => revenueAmount - costAmount;
}

class DailySalesSummary {
  const DailySalesSummary({
    required this.saleCount,
    required this.subtotalAmount,
    required this.discountAmount,
    required this.totalAmount,
    required this.paidAmount,
    required this.creditAmount,
    this.taxAmount = 0,
    this.cashAmount = 0,
    this.mobileWalletAmount = 0,
    this.cardAmount = 0,
    this.bankTransferAmount = 0,
    this.totalCostAmount = 0,
    this.voidedCount = 0,
    this.voidedAmount = 0,
    this.refundedCount = 0,
    this.refundedAmount = 0,
    this.cashOutExpenses = 0,
    this.topSellingProducts = const [],
  });

  final int saleCount;
  final int subtotalAmount;
  final int discountAmount;
  final int totalAmount;
  final int paidAmount;
  final int creditAmount;
  final int taxAmount;
  final int cashAmount;
  final int mobileWalletAmount;
  final int cardAmount;
  final int bankTransferAmount;
  final int totalCostAmount;
  final int voidedCount;
  final int voidedAmount;
  final int refundedCount;
  final int refundedAmount;
  final int cashOutExpenses;
  final List<TopSellingProduct> topSellingProducts;

  int get digitalPayAmount =>
      mobileWalletAmount + cardAmount + bankTransferAmount;

  int get netRevenueExclTax => totalAmount - taxAmount;

  int get grossProfitAmount => netRevenueExclTax - totalCostAmount;

  double get profitMarginPercent => netRevenueExclTax > 0
      ? (grossProfitAmount * 100.0 / netRevenueExclTax)
      : 0.0;
}

class LowStockItem {
  const LowStockItem({
    required this.counterId,
    required this.productId,
    required this.sku,
    required this.name,
    required this.qtyOnHand,
    required this.lowStockThreshold,
    this.baseUnitName = 'ခု',
  });

  final String counterId;
  final String productId;
  final String sku;
  final String name;
  final double qtyOnHand;
  final double lowStockThreshold;
  final String baseUnitName;

  bool get isOutOfStock => qtyOnHand <= 0;
}
