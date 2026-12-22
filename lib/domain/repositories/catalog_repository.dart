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
}
