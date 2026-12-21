import 'pos_enums.dart';
import 'product_entities.dart';
import 'shop_entities.dart';

class DiscountMath {
  const DiscountMath._();

  /// Computes exact integer MMK discount from either fixed amount or integer percentage.
  static int computeDiscountAmount({
    required int baseAmount,
    required DiscountMode mode,
    required int value,
  }) {
    if (baseAmount <= 0 || value <= 0) return 0;
    if (mode == DiscountMode.percent) {
      final pct = value.clamp(0, 100);
      return ((baseAmount * pct + 50) ~/ 100).clamp(0, baseAmount);
    }
    return value.clamp(0, baseAmount);
  }
}

class CartLine {
  const CartLine({
    required this.product,
    required this.unit,
    required this.qty,
    required this.unitPrice,
    this.discountAmount = 0,
    this.discountMode = DiscountMode.amount,
    this.discountValue = 0,
  });

  final Product product;
  final ProductUnit unit;
  final double qty;
  final int unitPrice;
  final int discountAmount;
  final DiscountMode discountMode;
  final int discountValue;

  double get baseQty => qty * unit.conversionToBase;

  int get grossTotal {
    if (qty == qty.truncateToDouble()) {
      return qty.toInt() * unitPrice;
    }
    final qtyMillis = (qty * 1000).round();
    return (qtyMillis * unitPrice + 500) ~/ 1000;
  }

  int get netTotal => (grossTotal - discountAmount).clamp(0, grossTotal);

  CartLine copyWith({
    Product? product,
    ProductUnit? unit,
    double? qty,
    int? unitPrice,
    int? discountAmount,
    DiscountMode? discountMode,
    int? discountValue,
  }) {
    return CartLine(
      product: product ?? this.product,
      unit: unit ?? this.unit,
      qty: qty ?? this.qty,
      unitPrice: unitPrice ?? this.unitPrice,
      discountAmount: discountAmount ?? this.discountAmount,
      discountMode: discountMode ?? this.discountMode,
      discountValue: discountValue ?? this.discountValue,
    );
  }
}

class HeldBill {
  const HeldBill({
    required this.id,
    required this.label,
    required this.items,
    required this.priceTier,
    this.orderDiscountMode = DiscountMode.amount,
    this.orderDiscountValue = 0,
    this.orderDiscount = 0,
    this.selectedCustomer,
    this.customerName = '',
    required this.heldByName,
    required this.heldAt,
  });

  final String id;
  final String label;
  final List<CartLine> items;
  final PriceTier priceTier;
  final DiscountMode orderDiscountMode;
  final int orderDiscountValue;
  final int orderDiscount;
  final Customer? selectedCustomer;
  final String customerName;
  final String heldByName;
  final DateTime heldAt;

  int get totalUnitCount => items.fold<int>(0, (sum, l) => sum + l.qty.ceil());

  int get subtotal => items.fold<int>(0, (sum, l) => sum + l.netTotal);

  int get estimatedNetBeforeTax =>
      (subtotal - orderDiscount).clamp(0, subtotal);
}

class TaxBreakdown {
  const TaxBreakdown({
    required this.mode,
    required this.ratePercent,
    required this.taxableAmount,
    required this.taxAmount,
  });

  final TaxMode mode;
  final double ratePercent;
  final int taxableAmount;
  final int taxAmount;
}

class SaleTotals {
  const SaleTotals({
    required this.subtotal,
    required this.itemDiscountsTotal,
    required this.orderDiscount,
    required this.netBeforeTax,
    required this.tax,
    required this.grandTotal,
    required this.totalUnitCount,
  });

  final int subtotal;
  final int itemDiscountsTotal;
  final int orderDiscount;
  final int netBeforeTax;
  final TaxBreakdown tax;
  final int grandTotal;
  final int totalUnitCount;
}

class PaymentEntry {
  const PaymentEntry({
    required this.method,
    required this.amount,
    this.referenceNo,
  });

  final PaymentMethod method;
  final int amount;
  final String? referenceNo;
}
