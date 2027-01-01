import '../entities/pos_enums.dart';
import '../entities/shop_entities.dart';
import '../errors/pos_failure.dart';
import '../repositories/inventory_repository.dart';

class AdjustInventoryUseCase {
  const AdjustInventoryUseCase(this._inventoryRepository);

  final InventoryRepository _inventoryRepository;

  Future<void> execute({
    required UserSession session,
    required String productId,
    required StockAdjustmentType movementType,
    required double qtyChange,
    String? note,
    DateTime? expiryDate,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('Stock ပြင်ဆင်ခွင့် မရှိပါ။');
    }
    if (qtyChange == 0) {
      throw const PosException('အရေအတွက် 0 ဖြစ်၍ မရပါ။');
    }
    final normalizedChange = movementType.isDeduction
        ? -qtyChange.abs()
        : qtyChange;
    await _inventoryRepository.adjustInventory(
      session: session,
      productId: productId,
      movementType: movementType,
      qtyChange: normalizedChange,
      note: note,
      expiryDate: normalizedChange > 0 ? expiryDate : null,
    );
  }
}
