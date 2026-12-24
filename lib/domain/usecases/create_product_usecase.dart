import '../entities/product_entities.dart';
import '../entities/shop_entities.dart';
import '../errors/pos_failure.dart';
import '../repositories/catalog_repository.dart';

class CreateProductUseCase {
  const CreateProductUseCase(this._catalogRepository);

  final CatalogRepository _catalogRepository;

  Future<void> execute({
    required UserSession session,
    required CreateProductInput input,
    required List<Product> existingProducts,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('ပစ္စည်းအသစ် ထည့်သွင်းခွင့် မရှိပါ။');
    }
    if (input.costPrice > 0 && !session.role.canEditCostPrice) {
      throw const PosException(
        'အရင်းဈေး သတ်မှတ်ရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'COST_PRICE_FORBIDDEN',
      );
    }
    if (input.hasVariantList &&
        input.variants.any((v) => v.costPrice > 0) &&
        !session.role.canEditCostPrice) {
      throw const PosException(
        'အရင်းဈေး သတ်မှတ်ရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'COST_PRICE_FORBIDDEN',
      );
    }
    if (input.name.trim().isEmpty) {
      throw const PosException('ပစ္စည်းအမည် ထည့်သွင်းပါ။');
    }
    if (input.baseUnitName.trim().isEmpty) {
      throw const PosException('အခြေခံယူနစ် ထည့်သွင်းပါ။');
    }

    final existingSkus = existingProducts
        .map((p) => p.sku.trim().toLowerCase())
        .toSet();
    final existingBarcodes = existingProducts
        .expand((p) => p.barcodes)
        .map((b) => b.trim().toLowerCase())
        .where((b) => b.isNotEmpty)
        .toSet();

    if (input.hasVariantList) {
      final batchSkus = <String>{};
      final batchBarcodes = <String>{};
      final resolvedVariants = <ProductVariantDraft>[];
      var autoSeq = existingProducts.length + 1;

      for (final v in input.variants) {
        if (!v.hasAttributes) {
          throw const PosException(
            'Variant တစ်ခုချင်းစီအတွက် အရောင်၊ ဆိုဒ် သို့မဟုတ် အရသာ အနည်းဆုံး တစ်ခု ထည့်သွင်းပါ။',
          );
        }
        if (v.retailPrice < 0) {
          throw const PosException('Variant ဈေးနှုန်း မှန်ကန်စွာ ထည့်သွင်းပါ။');
        }
        var sku = v.sku.trim();
        if (sku.isEmpty) {
          while (true) {
            final candidate = 'ITEM-${autoSeq.toString().padLeft(3, '0')}';
            autoSeq++;
            final lower = candidate.toLowerCase();
            if (!existingSkus.contains(lower) && !batchSkus.contains(lower)) {
              sku = candidate;
              break;
            }
          }
        }
        final skuLower = sku.toLowerCase();
        if (existingSkus.contains(skuLower) || !batchSkus.add(skuLower)) {
          throw PosException(
            'SKU "$sku" သည် အခြားပစ္စည်း/Variant တွင် ရှိပြီးသား ဖြစ်နေပါသည်။',
            code: 'DUPLICATE_SKU',
          );
        }

        final barcode = v.barcode?.trim() ?? '';
        if (barcode.isNotEmpty) {
          final barcodeLower = barcode.toLowerCase();
          if (existingBarcodes.contains(barcodeLower) ||
              !batchBarcodes.add(barcodeLower)) {
            throw PosException(
              'Barcode "$barcode" ကို အခြားပစ္စည်း/Variant တွင် အသုံးပြုပြီးသား ဖြစ်နေပါသည်။',
              code: 'DUPLICATE_BARCODE',
            );
          }
        }

        resolvedVariants.add(v.copyWith(sku: sku));
      }

      await _catalogRepository.createProduct(
        session: session,
        input: input.copyWith(variants: resolvedVariants),
      );
      return;
    }

    if (input.retailPrice < 0) {
      throw const PosException('ဈေးနှုန်း မှန်ကန်စွာ ထည့်သွင်းပါ။');
    }

    final singleBarcode = input.barcode?.trim() ?? '';
    if (singleBarcode.isNotEmpty &&
        existingBarcodes.contains(singleBarcode.toLowerCase())) {
      throw PosException(
        'Barcode "$singleBarcode" ကို အခြားပစ္စည်း/Variant တွင် အသုံးပြုပြီးသား ဖြစ်နေပါသည်။',
        code: 'DUPLICATE_BARCODE',
      );
    }

    final isAutoSku = input.sku.trim().isEmpty;
    var effectiveInput = isAutoSku
        ? input.copyWith(sku: _generateAutoSku(existingProducts))
        : input;

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await _catalogRepository.createProduct(
          session: session,
          input: effectiveInput,
        );
        return;
      } on PosException catch (e) {
        if (attempt == 0 && isAutoSku && e.code == 'DUPLICATE_SKU') {
          effectiveInput = input.copyWith(
            sku: 'ITEM-${DateTime.now().millisecondsSinceEpoch}',
          );
          continue;
        }
        rethrow;
      }
    }
  }

  Future<void> addVariant({
    required UserSession session,
    required Product baseProduct,
    required ProductVariantDraft variant,
    required List<Product> existingProducts,
    String? baseProductColor,
    String? baseProductSize,
    String? baseProductFlavor,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('Variant ထည့်သွင်းခွင့် မရှိပါ။');
    }
    if (!variant.hasAttributes) {
      throw const PosException(
        'Variant အတွက် အရောင်၊ ဆိုဒ် သို့မဟုတ် အရသာ အနည်းဆုံး တစ်ခု ထည့်သွင်းပါ။',
      );
    }
    if (variant.retailPrice < 0) {
      throw const PosException('ဈေးနှုန်း မှန်ကန်စွာ ထည့်သွင်းပါ။');
    }
    if (variant.costPrice > 0 && !session.role.canEditCostPrice) {
      throw const PosException(
        'အရင်းဈေး သတ်မှတ်ရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'COST_PRICE_FORBIDDEN',
      );
    }

    final existingSkus = existingProducts
        .map((p) => p.sku.trim().toLowerCase())
        .toSet();
    final existingBarcodes = existingProducts
        .expand((p) => p.barcodes)
        .map((b) => b.trim().toLowerCase())
        .where((b) => b.isNotEmpty)
        .toSet();

    var sku = variant.sku.trim();
    if (sku.isEmpty) {
      sku = _generateAutoSku(existingProducts);
    }
    if (existingSkus.contains(sku.toLowerCase())) {
      throw PosException(
        'SKU "$sku" သည် အခြားပစ္စည်း/Variant တွင် ရှိပြီးသား ဖြစ်နေပါသည်။',
        code: 'DUPLICATE_SKU',
      );
    }

    final barcode = variant.barcode?.trim() ?? '';
    if (barcode.isNotEmpty &&
        existingBarcodes.contains(barcode.toLowerCase())) {
      throw PosException(
        'Barcode "$barcode" ကို အခြားပစ္စည်း/Variant တွင် အသုံးပြုပြီးသား ဖြစ်နေပါသည်။',
        code: 'DUPLICATE_BARCODE',
      );
    }

    await _catalogRepository.addVariantToProduct(
      session: session,
      baseProductId: baseProduct.id,
      variant: variant.copyWith(sku: sku),
      baseProductColor: baseProductColor,
      baseProductSize: baseProductSize,
      baseProductFlavor: baseProductFlavor,
    );
  }

  String _generateAutoSku(List<Product> existingProducts) {
    final existing = existingProducts.map((p) => p.sku.toUpperCase()).toSet();
    var seq = existingProducts.length + 1;
    while (true) {
      final candidate = 'ITEM-${seq.toString().padLeft(3, '0')}';
      if (!existing.contains(candidate)) {
        return candidate;
      }
      seq++;
    }
  }
}
