import '../entities/cart_entities.dart';
import '../entities/pos_enums.dart';
import '../entities/product_entities.dart';

class CartMutationResult {
  const CartMutationResult({required this.items, this.errorMessage});

  final List<CartLine> items;
  final String? errorMessage;
}

/// Pure Dart business logic for cart line validation, stock reservation, and unit/price updates.
class ManageCartUseCase {
  const ManageCartUseCase();

  double reservedBaseQtyForProduct(
    List<CartLine> cart,
    String productId, {
    int? excludeIndex,
  }) {
    var total = 0.0;
    for (var i = 0; i < cart.length; i++) {
      if (excludeIndex == i) continue;
      if (cart[i].product.id == productId) {
        total += cart[i].baseQty;
      }
    }
    return total;
  }

  double remainingBaseStock(List<CartLine> cart, Product product) {
    final reserved = reservedBaseQtyForProduct(cart, product.id);
    return (product.stockOnHand - reserved).clamp(0.0, double.infinity);
  }

  CartMutationResult addProduct({
    required List<CartLine> cart,
    required Product product,
    required PriceTier priceTier,
    required bool allowNegativeStock,
    ProductUnit? unit,
    double qty = 1,
  }) {
    final chosenUnit = unit ?? product.defaultUnit;
    if (product.trackInventory && !allowNegativeStock) {
      final neededBase = qty * chosenUnit.conversionToBase;
      final available = remainingBaseStock(cart, product);
      if (neededBase > available) {
        return CartMutationResult(
          items: cart,
          errorMessage:
              '${product.name} အတွက် လက်ကျန် ${available.toInt()} ${product.baseUnitName} သာ ကျန်ရှိပါသည်။',
        );
      }
    }

    final updated = List<CartLine>.from(cart);
    final existingIndex = updated.indexWhere(
      (line) => line.product.id == product.id && line.unit.id == chosenUnit.id,
    );

    if (existingIndex >= 0) {
      final existing = updated[existingIndex];
      final nextQty = existing.qty + qty;
      final nextGross = existing.copyWith(qty: nextQty).grossTotal;
      updated[existingIndex] = _withRecalculatedDiscount(
        existing.copyWith(qty: nextQty),
        nextGross: nextGross,
      );
    } else {
      updated.add(
        CartLine(
          product: product,
          unit: chosenUnit,
          qty: qty,
          unitPrice: chosenUnit.priceFor(priceTier),
        ),
      );
    }

    return CartMutationResult(items: updated);
  }

  CartMutationResult updateLineQuantity({
    required List<CartLine> cart,
    required int index,
    required double newQty,
    required bool allowNegativeStock,
  }) {
    if (index < 0 || index >= cart.length) {
      return CartMutationResult(items: cart);
    }
    if (newQty <= 0) {
      final updated = List<CartLine>.from(cart)..removeAt(index);
      return CartMutationResult(items: updated);
    }

    final line = cart[index];
    if (line.product.trackInventory && !allowNegativeStock) {
      final otherReserved = reservedBaseQtyForProduct(
        cart,
        line.product.id,
        excludeIndex: index,
      );
      final available = line.product.stockOnHand - otherReserved;
      final neededBase = newQty * line.unit.conversionToBase;
      if (neededBase > available) {
        return CartMutationResult(
          items: cart,
          errorMessage:
              'လက်ကျန် ${(available / line.unit.conversionToBase).floor()} ${line.unit.unitName} သာ ကျန်ရှိပါသည်။',
        );
      }
    }

    final updated = List<CartLine>.from(cart);
    final nextGross = line.copyWith(qty: newQty).grossTotal;
    updated[index] = _withRecalculatedDiscount(
      line.copyWith(qty: newQty),
      nextGross: nextGross,
    );
    return CartMutationResult(items: updated);
  }

  CartMutationResult changeLineUnit({
    required List<CartLine> cart,
    required int index,
    required ProductUnit newUnit,
    required PriceTier priceTier,
    required bool allowNegativeStock,
  }) {
    if (index < 0 || index >= cart.length) {
      return CartMutationResult(items: cart);
    }
    final line = cart[index];

    if (line.product.trackInventory && !allowNegativeStock) {
      final otherReserved = reservedBaseQtyForProduct(
        cart,
        line.product.id,
        excludeIndex: index,
      );
      final available = line.product.stockOnHand - otherReserved;
      final neededBase = line.qty * newUnit.conversionToBase;
      if (neededBase > available) {
        return CartMutationResult(
          items: cart,
          errorMessage:
              '${line.qty.toInt()} × ${newUnit.unitName} အတွက် လက်ကျန်မလုံလောက်ပါ။',
        );
      }
    }

    final newPrice = newUnit.priceFor(priceTier);
    final updated = List<CartLine>.from(cart);
    final nextGross = line
        .copyWith(unit: newUnit, unitPrice: newPrice)
        .grossTotal;
    updated[index] = _withRecalculatedDiscount(
      line.copyWith(unit: newUnit, unitPrice: newPrice),
      nextGross: nextGross,
    );
    return CartMutationResult(items: updated);
  }

  List<CartLine> applyPriceTier(List<CartLine> cart, PriceTier tier) {
    return cart.map((line) {
      final nextPrice = line.unit.priceFor(tier);
      final nextGross = line.copyWith(unitPrice: nextPrice).grossTotal;
      return _withRecalculatedDiscount(
        line.copyWith(unitPrice: nextPrice),
        nextGross: nextGross,
      );
    }).toList();
  }

  List<CartLine> updateLineDiscount(
    List<CartLine> cart,
    int index,
    int discountValue, {
    DiscountMode mode = DiscountMode.amount,
  }) {
    if (index < 0 || index >= cart.length) return cart;
    final line = cart[index];
    final safeValue = mode == DiscountMode.percent
        ? discountValue.clamp(0, 100)
        : discountValue.clamp(0, line.grossTotal);
    final computedAmount = DiscountMath.computeDiscountAmount(
      baseAmount: line.grossTotal,
      mode: mode,
      value: safeValue,
    );
    final updated = List<CartLine>.from(cart);
    updated[index] = line.copyWith(
      discountMode: safeValue <= 0 ? DiscountMode.amount : mode,
      discountValue: safeValue <= 0 ? 0 : safeValue,
      discountAmount: computedAmount,
    );
    return updated;
  }

  CartLine _withRecalculatedDiscount(CartLine line, {required int nextGross}) {
    if (line.discountMode == DiscountMode.percent) {
      return line.copyWith(
        discountAmount: DiscountMath.computeDiscountAmount(
          baseAmount: nextGross,
          mode: DiscountMode.percent,
          value: line.discountValue,
        ),
      );
    }
    final clamped = line.discountAmount.clamp(0, nextGross);
    return line.copyWith(discountAmount: clamped, discountValue: clamped);
  }

  Product? findByBarcodeOrSku(List<Product> products, String rawCode) {
    final code = rawCode.trim().toLowerCase();
    if (code.isEmpty) return null;
    for (final product in products) {
      if (product.sku.toLowerCase() == code ||
          product.barcodes.any((b) => b.toLowerCase() == code)) {
        return product;
      }
    }
    return null;
  }
}
