import '../entities/account_entities.dart';
import '../entities/product_entities.dart';
import '../entities/shop_entities.dart';

abstract class CatalogRepository {
  Future<void> updateProductPhoto({
    required UserSession session,
    required String productId,
    required String? photoBase64,
  });
  Future<List<PriceListInfo>> fetchPriceLists({required UserSession session});

  Future<List<Category>> fetchCategories({required UserSession session});

  Future<List<Product>> fetchProducts({required UserSession session});

  Future<List<Customer>> fetchCustomers({required UserSession session});

  Future<Category> createCategory({
    required UserSession session,
    required String name,
  });

  Future<void> deleteCategory({
    required UserSession session,
    required String categoryId,
  });

  Future<List<String>> fetchUnits({required StoreBusinessType businessType});

  Future<void> createUnit({
    required StoreBusinessType businessType,
    required String name,
  });

  Future<void> deleteUnit({
    required StoreBusinessType businessType,
    required String name,
  });

  Future<void> restoreDefaultUnits({required StoreBusinessType businessType});

  Future<Customer> createCustomer({
    required UserSession session,
    required String name,
    String? phone,
  });

  Future<void> createProduct({
    required UserSession session,
    required CreateProductInput input,
  });

  Future<String> updateProduct({
    required UserSession session,
    required UpdateProductInput input,
  });

  Future<void> addVariantToProduct({
    required UserSession session,
    required String baseProductId,
    required ProductVariantDraft variant,
    String? baseProductColor,
    String? baseProductSize,
    String? baseProductFlavor,
  });

  Future<Product> addProductBarcode({
    required UserSession session,
    required String productId,
    required String barcode,
  });

  /// Archives or restores a product. Needs Manager/Owner approval.
  Future<void> setProductArchived({
    required UserSession session,
    required String productId,
    required bool archived,
    required StaffMember approver,
  });

  /// Deletes a product permanently. Needs Owner approval, zero stock and no
  /// sales history.
  Future<void> deleteProductPermanently({
    required UserSession session,
    required String productId,
    required StaffMember approver,
  });
}
