import '../entities/cart_entities.dart';
import '../entities/pos_enums.dart';

/// Pure Dart business logic for calculating line totals, discounts, taxes, and grand total.
class CalculateTaxUseCase {
  const CalculateTaxUseCase();

  SaleTotals execute({
    required List<CartLine> items,
    required int orderDiscount,
    TaxMode taxMode = TaxMode.none,
    double taxRatePercent = 0,
  }) {
    final subtotal = items.fold<int>(0, (sum, line) => sum + line.netTotal);
    final itemDiscountsTotal = items.fold<int>(
      0,
      (sum, line) => sum + line.discountAmount,
    );
    final clampedOrderDiscount = orderDiscount.clamp(0, subtotal);
    final netBeforeDiscountedTax = (subtotal - clampedOrderDiscount).clamp(
      0,
      subtotal,
    );
    final safeRate = taxRatePercent.clamp(0.0, 100.0);
    // Convert percentage rate to basis points (1% = 100 bps) for exact integer math.
    final rateBps = (safeRate * 100).round();

    final int taxableAmount;
    final int taxAmount;
    final int grandTotal;

    if (taxMode == TaxMode.none ||
        rateBps == 0 ||
        netBeforeDiscountedTax == 0) {
      taxableAmount = netBeforeDiscountedTax;
      taxAmount = 0;
      grandTotal = netBeforeDiscountedTax;
    } else if (taxMode == TaxMode.exclusive) {
      taxableAmount = netBeforeDiscountedTax;
      taxAmount = (netBeforeDiscountedTax * rateBps + 5000) ~/ 10000;
      grandTotal = netBeforeDiscountedTax + taxAmount;
    } else {
      // Tax inclusive: extract tax portion from the net price using integer math.
      final divisor = 10000 + rateBps;
      taxableAmount =
          (netBeforeDiscountedTax * 10000 + divisor ~/ 2) ~/ divisor;
      taxAmount = (netBeforeDiscountedTax - taxableAmount).clamp(
        0,
        netBeforeDiscountedTax,
      );
      grandTotal = netBeforeDiscountedTax;
    }

    final totalUnitCount = items.fold<int>(
      0,
      (sum, line) => sum + line.qty.round(),
    );

    return SaleTotals(
      subtotal: subtotal,
      itemDiscountsTotal: itemDiscountsTotal,
      orderDiscount: clampedOrderDiscount,
      netBeforeTax: netBeforeDiscountedTax,
      tax: TaxBreakdown(
        mode: taxMode,
        ratePercent: safeRate,
        taxableAmount: taxableAmount,
        taxAmount: taxAmount,
      ),
      grandTotal: grandTotal,
      totalUnitCount: totalUnitCount,
    );
  }
}
