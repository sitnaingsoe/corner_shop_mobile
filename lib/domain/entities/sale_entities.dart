import 'cart_entities.dart';
import 'pos_enums.dart';

class ReceiptLine {
  const ReceiptLine({
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.qty,
    required this.unitPrice,
    required this.discountAmount,
    required this.lineTotal,
    this.costTotal = 0,
  });

  factory ReceiptLine.fromCartLine(CartLine line) {
    return ReceiptLine(
      productId: line.product.id,
      productName: line.product.name,
      unitName: line.unit.unitName,
      qty: line.qty,
      unitPrice: line.unitPrice,
      discountAmount: line.discountAmount,
      lineTotal: line.netTotal,
      costTotal: (line.baseQty * line.product.costPrice).round(),
    );
  }

  final String productId;
  final String productName;
  final String unitName;
  final double qty;
  final int unitPrice;
  final int discountAmount;
  final int lineTotal;
  final int costTotal;
}

class SaleReceipt {
  const SaleReceipt({
    required this.id,
    required this.invoiceNumber,
    required this.createdAt,
    required this.shopName,
    required this.counterName,
    required this.counterCode,
    required this.cashierName,
    required this.priceTier,
    required this.items,
    required this.subtotal,
    required this.itemDiscountsTotal,
    required this.orderDiscount,
    this.taxAmount = 0,
    required this.totalAmount,
    required this.payments,
    required this.paidAmount,
    required this.changeAmount,
    this.customerName,
    this.syncStatus = SyncStatus.synced,
    this.syncError,
    this.status = SaleStatus.completed,
    this.statusReason,
    this.statusUpdatedAt,
    this.approvedByName,
    this.deliveryStatus,
    this.deliveryAddress,
    this.deliveryDate,
    this.deliveryFee = 0,
  });

  final String id;
  final String invoiceNumber;
  final DateTime createdAt;
  final String shopName;
  final String counterName;
  final String counterCode;
  final String cashierName;
  final PriceTier priceTier;
  final List<ReceiptLine> items;
  final int subtotal;
  final int itemDiscountsTotal;
  final int orderDiscount;
  final int taxAmount;
  final int totalAmount;
  final List<PaymentEntry> payments;
  final int paidAmount;
  final int changeAmount;
  final String? customerName;
  final SyncStatus syncStatus;
  final String? syncError;
  final SaleStatus status;
  final String? statusReason;
  final DateTime? statusUpdatedAt;
  final String? approvedByName;
  final DeliveryStatus? deliveryStatus;
  final String? deliveryAddress;
  final DateTime? deliveryDate;
  final int deliveryFee;

  bool get hasDelivery =>
      deliveryStatus != null ||
      (deliveryAddress?.trim().isNotEmpty ?? false) ||
      deliveryDate != null ||
      deliveryFee > 0;

  bool get isDeliveryPending =>
      deliveryStatus == DeliveryStatus.pending ||
      deliveryStatus == DeliveryStatus.ready;

  SaleReceipt copyWith({
    SyncStatus? syncStatus,
    Object? syncError = _sentinel,
    String? id,
    String? invoiceNumber,
    SaleStatus? status,
    String? statusReason,
    DateTime? statusUpdatedAt,
    String? approvedByName,
    DeliveryStatus? deliveryStatus,
    String? deliveryAddress,
    DateTime? deliveryDate,
    int? deliveryFee,
  }) {
    return SaleReceipt(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      createdAt: createdAt,
      shopName: shopName,
      counterName: counterName,
      counterCode: counterCode,
      cashierName: cashierName,
      priceTier: priceTier,
      items: items,
      subtotal: subtotal,
      itemDiscountsTotal: itemDiscountsTotal,
      orderDiscount: orderDiscount,
      taxAmount: taxAmount,
      totalAmount: totalAmount,
      payments: payments,
      paidAmount: paidAmount,
      changeAmount: changeAmount,
      customerName: customerName,
      syncStatus: syncStatus ?? this.syncStatus,
      syncError: identical(syncError, _sentinel)
          ? this.syncError
          : syncError as String?,
      status: status ?? this.status,
      statusReason: statusReason ?? this.statusReason,
      statusUpdatedAt: statusUpdatedAt ?? this.statusUpdatedAt,
      approvedByName: approvedByName ?? this.approvedByName,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      deliveryDate: deliveryDate ?? this.deliveryDate,
      deliveryFee: deliveryFee ?? this.deliveryFee,
    );
  }
}

const Object _sentinel = Object();

class SyncBatchResult {
  const SyncBatchResult({
    required this.syncedCount,
    required this.remainingPendingCount,
    required this.needsAttentionCount,
    this.hadNetworkError = false,
    this.lastErrorMessage,
  });

  final int syncedCount;
  final int remainingPendingCount;
  final int needsAttentionCount;
  final bool hadNetworkError;
  final String? lastErrorMessage;
}
