import 'pos_enums.dart';

class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.phone,
    this.address,
    this.note,
    this.payableBalance = 0,
    this.paymentTermDays = 0,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String? phone;
  final String? address;
  final String? note;
  final int payableBalance;

  /// Default credit period in days (0 = cash / due on receipt, e.g. 7, 14, 30).
  final int paymentTermDays;
  final DateTime createdAt;

  bool get hasPayable => payableBalance > 0;

  Supplier copyWith({
    String? name,
    String? phone,
    String? address,
    String? note,
    int? payableBalance,
    int? paymentTermDays,
  }) {
    return Supplier(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      note: note ?? this.note,
      payableBalance: payableBalance ?? this.payableBalance,
      paymentTermDays: paymentTermDays ?? this.paymentTermDays,
      createdAt: createdAt,
    );
  }
}

class PurchaseOrderItem {
  const PurchaseOrderItem({
    required this.id,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unitId,
    required this.unitName,
    required this.conversionToBase,
    required this.orderedQty,
    required this.receivedQty,
    required this.unitCost,
  });

  final String id;
  final String productId;
  final String productName;
  final String sku;
  final String unitId;
  final String unitName;
  final double conversionToBase;
  final double orderedQty;
  final double receivedQty;
  final int unitCost;

  double get remainingQty =>
      (orderedQty - receivedQty).clamp(0.0, double.infinity);

  bool get isFullyReceived => remainingQty <= 0.0001;

  int get lineTotal => (orderedQty * unitCost).round();

  int get receivedTotal => (receivedQty * unitCost).round();

  double get baseUnitCost =>
      conversionToBase > 0 ? unitCost / conversionToBase : unitCost.toDouble();

  PurchaseOrderItem copyWith({
    double? orderedQty,
    double? receivedQty,
    int? unitCost,
  }) {
    return PurchaseOrderItem(
      id: id,
      productId: productId,
      productName: productName,
      sku: sku,
      unitId: unitId,
      unitName: unitName,
      conversionToBase: conversionToBase,
      orderedQty: orderedQty ?? this.orderedQty,
      receivedQty: receivedQty ?? this.receivedQty,
      unitCost: unitCost ?? this.unitCost,
    );
  }
}

class PurchaseOrder {
  const PurchaseOrder({
    required this.id,
    required this.poNumber,
    required this.supplierId,
    required this.supplierName,
    required this.status,
    required this.items,
    required this.orderedTotalAmount,
    required this.receivedAmount,
    required this.paidAmount,
    required this.createdBy,
    required this.createdAt,
    this.note,
    this.receivedAt,
  });

  final String id;
  final String poNumber;
  final String supplierId;
  final String supplierName;
  final PurchaseOrderStatus status;
  final List<PurchaseOrderItem> items;
  final int orderedTotalAmount;
  final int receivedAmount;
  final int paidAmount;
  final String? note;
  final String createdBy;
  final DateTime createdAt;
  final DateTime? receivedAt;

  int get balanceDue => (receivedAmount - paidAmount).clamp(0, 1 << 60);

  bool get isPaid => receivedAmount > 0 && balanceDue == 0;

  bool get canReceive =>
      status == PurchaseOrderStatus.ordered ||
      status == PurchaseOrderStatus.partiallyReceived;

  bool get canCancel => status == PurchaseOrderStatus.ordered;

  /// Reference date used to calculate AP aging and payment due date.
  DateTime get payableReferenceDate => receivedAt ?? createdAt;

  /// Number of full days elapsed since receipt (or creation).
  int ageDays({DateTime? now}) {
    final ref = payableReferenceDate.toLocal();
    final today = (now ?? DateTime.now()).toLocal();
    final refDay = DateTime(ref.year, ref.month, ref.day);
    final todayDay = DateTime(today.year, today.month, today.day);
    final diff = todayDay.difference(refDay).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// Due date based on the supplier's [paymentTermDays] when balance is unpaid.
  DateTime? dueDateForTerm(int paymentTermDays) {
    if (balanceDue <= 0) return null;
    final ref = payableReferenceDate.toLocal();
    return DateTime(
      ref.year,
      ref.month,
      ref.day,
    ).add(Duration(days: paymentTermDays < 0 ? 0 : paymentTermDays));
  }

  /// Number of days past due (> 0 means overdue). Returns 0 when paid or not due.
  int overdueDaysForTerm(int paymentTermDays, {DateTime? now}) {
    final due = dueDateForTerm(paymentTermDays);
    if (due == null) return 0;
    final today = (now ?? DateTime.now()).toLocal();
    final todayDay = DateTime(today.year, today.month, today.day);
    final diff = todayDay.difference(due).inDays;
    return diff > 0 ? diff : 0;
  }
}

class SupplierLedgerEntry {
  const SupplierLedgerEntry({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.actorUserId,
    required this.actorName,
    required this.createdAt,
    this.paymentMethod,
    this.referenceNo,
    this.purchaseOrderId,
    this.poNumber,
    this.note,
  });

  final String id;
  final String supplierId;
  final String supplierName;
  final SupplierTransactionType type;
  final int amount;
  final int balanceAfter;
  final PaymentMethod? paymentMethod;
  final String? referenceNo;
  final String? purchaseOrderId;
  final String? poNumber;
  final String? note;
  final String actorUserId;
  final String actorName;
  final DateTime createdAt;

  bool get increasesPayable => type == SupplierTransactionType.purchaseReceive;
}

class CreatePurchaseOrderItemInput {
  const CreatePurchaseOrderItemInput({
    required this.productId,
    required this.unitId,
    required this.qty,
    required this.unitCost,
    this.expiryDate,
  });

  final String productId;
  final String unitId;
  final double qty;
  final int unitCost;
  final DateTime? expiryDate;
}

class ReceivePurchaseItemInput {
  const ReceivePurchaseItemInput({
    required this.purchaseOrderItemId,
    required this.receiveQty,
    this.unitCostOverride,
    this.expiryDate,
  });

  final String purchaseOrderItemId;
  final double receiveQty;
  final int? unitCostOverride;
  final DateTime? expiryDate;
}

class CostUpdateSummary {
  const CostUpdateSummary({
    required this.productId,
    required this.productName,
    required this.previousQty,
    required this.receivedBaseQty,
    required this.previousCostPrice,
    required this.incomingBaseUnitCost,
    required this.newWeightedCostPrice,
  });

  final String productId;
  final String productName;
  final double previousQty;
  final double receivedBaseQty;
  final int previousCostPrice;
  final int incomingBaseUnitCost;
  final int newWeightedCostPrice;
}
