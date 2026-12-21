import '../errors/pos_failure.dart';

/// Computes updated Weighted Average Cost (COGS) per base unit when new stock arrives.
class CalculateWeightedAverageCostUseCase {
  const CalculateWeightedAverageCostUseCase();

  int execute({
    required double currentStockBase,
    required int currentCostPrice,
    required double receivedBaseQty,
    required int totalIncomingCostMmk,
  }) {
    if (receivedBaseQty < 0 || !receivedBaseQty.isFinite) {
      throw const PosException('လက်ခံမည့် အရေအတွက် မမှန်ကန်ပါ။');
    }
    if (totalIncomingCostMmk < 0) {
      throw const PosException('အဝယ်အရင်းတန်ဖိုး 0 ထက် မနည်းရပါ။');
    }
    if (receivedBaseQty == 0) {
      return currentCostPrice.clamp(0, 1 << 60);
    }

    // If prior stock is zero or negative, the new batch sets the unit COGS directly.
    if (currentStockBase <= 0) {
      return (totalIncomingCostMmk / receivedBaseQty).round().clamp(0, 1 << 60);
    }

    final safeExistingCost = currentCostPrice < 0 ? 0 : currentCostPrice;
    final existingValue = currentStockBase * safeExistingCost;
    final totalQty = currentStockBase + receivedBaseQty;
    if (totalQty <= 0) {
      return (totalIncomingCostMmk / receivedBaseQty).round().clamp(0, 1 << 60);
    }

    return ((existingValue + totalIncomingCostMmk) / totalQty).round().clamp(
      0,
      1 << 60,
    );
  }
}
