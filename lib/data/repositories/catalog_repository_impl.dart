// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/account_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../../domain/utils/pos_sync_policy.dart';
import '../local/datasources/local_datasource_interfaces.dart';
import '../local/session_preferences.dart';
import '../remote/dio_pos_api_client.dart';

/// Local-first catalog repository.
/// Products, prices, categories and customers are managed in the local
/// database. Server POS sync is off by default. When [enableServerSync] is
/// true (and live mode is on), the server is only read once to seed an empty
/// local store.
class CatalogRepositoryImpl implements CatalogRepository {
  @override
  Future<void> updateProductPhoto({
    required UserSession session,
    required String productId,
    required String? photoBase64,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('ပစ္စည်းပုံ ပြင်ဆင်ခွင့် မရှိပါ။');
    }
    await _local.updateProductPhoto(productId, photoBase64);
  }

  @override
  Future<String> updateProduct({
    required UserSession session,
    required UpdateProductInput input,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('ပစ္စည်းအချက်အလက် ပြင်ဆင်ခွင့် မရှိပါ။');
    }
    if (input.costPrice != null && !session.role.canEditCostPrice) {
      throw const PosException(
        'အရင်းဈေး ပြင်ဆင်ရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
      );
    }
    return _local.updateLocalProduct(input);
  }
  CatalogRepositoryImpl({
    required SessionPreferences preferences,
    required CatalogLocalDataSource localDataSource,
    required DioPosApiClient apiClient,
    bool enableServerSync = serverPosSyncEnabledDefault,
  }) : _preferences = preferences,
       _local = localDataSource,
       _apiClient = apiClient,
       _enableServerSync = enableServerSync;

  final SessionPreferences _preferences;
  final CatalogLocalDataSource _local;
  final DioPosApiClient _apiClient;
  final bool _enableServerSync;

  Future<bool> _isLive() async =>
      _enableServerSync && (await _preferences.load()).useLiveServer;

  @override
  Future<List<PriceListInfo>> fetchPriceLists({
    required UserSession session,
  }) async {
    final live = await _isLive();
    final local = await _local.getPriceLists();
    if (local.isNotEmpty || !live) return local;
    try {
      final remote = await _apiClient.fetchPriceLists(
        token: session.token,
        tenantId: session.shop.id,
      );
      await _local.replaceCatalog(priceLists: remote);
      return await _local.getPriceLists();
    } on PosException catch (e) {
      if (e.code == 'NETWORK_ERROR') return local;
      rethrow;
    }
  }

  @override
  Future<List<Category>> fetchCategories({required UserSession session}) async {
    final live = await _isLive();
    final local = await _local.getCategories();
    if (local.isNotEmpty || !live) return local;
    try {
      final remote = await _apiClient.fetchCategories(
        token: session.token,
        tenantId: session.shop.id,
      );
      await _local.replaceCatalog(categories: remote);
      return await _local.getCategories();
    } on PosException catch (e) {
      if (e.code == 'NETWORK_ERROR') return local;
      rethrow;
    }
  }

  @override
  Future<List<Product>> fetchProducts({required UserSession session}) async {
    final live = await _isLive();
    final local = await _local.getProducts();
    if (local.isNotEmpty || !live) return local;
    try {
      final remote = await _apiClient.fetchProducts(
        token: session.token,
        tenantId: session.shop.id,
        counterId: session.counter.id,
      );
      await _local.replaceCatalog(products: remote);
      return await _local.getProducts();
    } on PosException catch (e) {
      if (e.code == 'NETWORK_ERROR') return local;
      rethrow;
    }
  }

  @override
  Future<List<Customer>> fetchCustomers({required UserSession session}) async {
    final live = await _isLive();
    final local = await _local.getCustomers();
    if (local.isNotEmpty || !live) return local;
    try {
      final remote = await _apiClient.fetchCustomers(
        token: session.token,
        tenantId: session.shop.id,
      );
      await _local.replaceCatalog(customers: remote);
      return await _local.getCustomers();
    } on PosException catch (e) {
      if (e.code == 'NETWORK_ERROR') return local;
      rethrow;
    }
  }

  @override
  Future<Category> createCategory({
    required UserSession session,
    required String name,
  }) async {
    final created = Category(
      id: 'cat-local-${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
    );
    await _local.upsertCategory(created);
    return created;
  }

  @override
  Future<void> deleteCategory({
    required UserSession session,
    required String categoryId,
  }) async {
    await _local.deleteCategory(categoryId);
  }

  @override
  Future<List<String>> fetchUnits({required StoreBusinessType businessType}) {
    return _local.getUnitsForBusinessType(businessType);
  }

  @override
  Future<void> createUnit({
    required StoreBusinessType businessType,
    required String name,
  }) {
    return _local.createShopUnit(businessType: businessType, name: name);
  }

  @override
  Future<void> deleteUnit({
    required StoreBusinessType businessType,
    required String name,
  }) {
    return _local.deleteShopUnit(businessType: businessType, name: name);
  }

  @override
  Future<void> restoreDefaultUnits({required StoreBusinessType businessType}) {
    return _local.restoreDefaultShopUnits(businessType);
  }

  @override
  Future<Customer> createCustomer({
    required UserSession session,
    required String name,
    String? phone,
  }) async {
    final created = Customer(
      id: 'cust-${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      phone: phone?.trim().isEmpty == true ? null : phone?.trim(),
      creditLimit: 50000,
    );
    await _local.upsertCustomer(created);
    return created;
  }

  @override
  Future<void> createProduct({
    required UserSession session,
    required CreateProductInput input,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('ပစ္စည်းအသစ် ထည့်သွင်းခွင့် မရှိပါ။');
    }
    final setsCost =
        input.costPrice > 0 ||
        input.variants.any((v) => v.costPrice > 0);
    if (setsCost && !session.role.canEditCostPrice) {
      throw const PosException(
        'အရင်းဈေး သတ်မှတ်ရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'COST_PRICE_FORBIDDEN',
      );
    }
    await _local.createLocalProduct(input);
  }

  @override
  Future<void> addVariantToProduct({
    required UserSession session,
    required String baseProductId,
    required ProductVariantDraft variant,
    String? baseProductColor,
    String? baseProductSize,
    String? baseProductFlavor,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('Variant ထည့်သွင်းခွင့် မရှိပါ။');
    }
    if (variant.costPrice > 0 && !session.role.canEditCostPrice) {
      throw const PosException(
        'အရင်းဈေး သတ်မှတ်ရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'COST_PRICE_FORBIDDEN',
      );
    }
    await _local.addVariantToLocalProduct(
      baseProductId: baseProductId,
      variant: variant,
      baseProductColor: baseProductColor,
      baseProductSize: baseProductSize,
      baseProductFlavor: baseProductFlavor,
    );
  }

  @override
  Future<Product> addProductBarcode({
    required UserSession session,
    required String productId,
    required String barcode,
  }) async {
    return _local.addBarcodeToLocalProduct(
      productId: productId,
      barcode: barcode,
    );
  }

  @override
  Future<void> setProductArchived({
    required UserSession session,
    required String productId,
    required bool archived,
    required StaffMember approver,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('ပစ္စည်း Archive လုပ်ခွင့် မရှိပါ။');
    }
    if (!approver.role.isManagerOrOwner) {
      throw const PosException(
        'ပစ္စည်း Archive/ပြန်ဖွင့်ရန် Manager သို့မဟုတ် Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'ARCHIVE_APPROVAL_REQUIRED',
      );
    }
    await _local.setProductArchived(productId, archived: archived);
  }

  @override
  Future<void> deleteProductPermanently({
    required UserSession session,
    required String productId,
    required StaffMember approver,
  }) async {
    if (!session.role.canManageCatalogAndStock) {
      throw const PosException('ပစ္စည်း ဖျက်ခွင့် မရှိပါ။');
    }
    if (approver.role != UserRole.owner) {
      throw const PosException(
        'ပစ္စည်းကို အပြီးဖျက်ရန် Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
        code: 'DELETE_APPROVAL_REQUIRED',
      );
    }
    await _local.deleteProductLocalPermanently(productId);
  }
}
