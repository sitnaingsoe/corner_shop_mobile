import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/account_entities.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/repositories/catalog_repository.dart';
import 'auth_provider.dart';
import 'di_providers.dart';

class ProductGroup {
  const ProductGroup({
    required this.groupKey,
    required this.displayName,
    required this.variants,
  });

  final String groupKey;
  final String displayName;
  final List<Product> variants;

  bool get isMultiVariant => variants.length > 1;
  Product get primary => variants.first;
}

class CatalogState {
  const CatalogState({
    this.priceLists = const [],
    this.categories = const [],
    this.products = const [],
    this.customers = const [],
    this.unitsByType = const {},
    this.favoriteProductIds = const [],
    this.priceReviewItems = const {},
    this.selectedCategoryId,
    this.searchQuery = '',
  });

  final List<PriceListInfo> priceLists;
  final List<Category> categories;
  final List<Product> products;
  final List<Customer> customers;
  final Map<StoreBusinessType, List<String>> unitsByType;
  final List<String> favoriteProductIds;
  final Map<String, PriceReviewItem> priceReviewItems;
  final String? selectedCategoryId;
  final String searchQuery;

  bool isFavoriteProduct(String productId) =>
      favoriteProductIds.contains(productId);

  bool needsPriceReview(String productId) =>
      priceReviewItems.containsKey(productId);

  List<({Product product, PriceReviewItem review})> get priceReviewList {
    if (priceReviewItems.isEmpty || products.isEmpty) return const [];
    final byId = {for (final p in products) p.id: p};
    final list = <({Product product, PriceReviewItem review})>[];
    for (final entry in priceReviewItems.values) {
      final prod = byId[entry.productId];
      if (prod != null) {
        list.add((product: prod, review: entry));
      }
    }
    list.sort((a, b) => b.review.changedAt.compareTo(a.review.changedAt));
    return list;
  }

  List<Product> get favoriteProducts {
    if (favoriteProductIds.isEmpty || products.isEmpty) return const [];
    final byId = {for (final p in products) p.id: p};
    return [
      for (final id in favoriteProductIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  List<String> unitsFor(StoreBusinessType businessType) =>
      unitsByType[businessType] ?? businessType.unitPresets;

  List<Product> get filteredProducts {
    final query = searchQuery.trim().toLowerCase();
    return products.where((product) {
      if (selectedCategoryId != null &&
          product.categoryId != selectedCategoryId) {
        return false;
      }
      if (query.isEmpty) return true;
      if (product.name.toLowerCase().contains(query)) return true;
      if (product.sku.toLowerCase().contains(query)) return true;
      if (product.displayGroupName.toLowerCase().contains(query)) return true;
      if (product.variantLabel.toLowerCase().contains(query)) return true;
      return product.barcodes.any((code) => code.toLowerCase().contains(query));
    }).toList();
  }

  List<ProductGroup> get groupedFilteredProducts {
    final filtered = filteredProducts;
    final groups = <String, List<Product>>{};
    for (final p in filtered) {
      groups.putIfAbsent(p.groupKey, () => []).add(p);
    }
    return groups.entries.map((entry) {
      final variants = entry.value;
      return ProductGroup(
        groupKey: entry.key,
        displayName: variants.length > 1
            ? variants.first.displayGroupName
            : variants.first.name,
        variants: variants,
      );
    }).toList();
  }

  CatalogState copyWith({
    List<PriceListInfo>? priceLists,
    List<Category>? categories,
    List<Product>? products,
    List<Customer>? customers,
    Map<StoreBusinessType, List<String>>? unitsByType,
    List<String>? favoriteProductIds,
    Map<String, PriceReviewItem>? priceReviewItems,
    Object? selectedCategoryId = _sentinel,
    String? searchQuery,
  }) {
    return CatalogState(
      priceLists: priceLists ?? this.priceLists,
      categories: categories ?? this.categories,
      products: products ?? this.products,
      customers: customers ?? this.customers,
      unitsByType: unitsByType ?? this.unitsByType,
      favoriteProductIds: favoriteProductIds ?? this.favoriteProductIds,
      priceReviewItems: priceReviewItems ?? this.priceReviewItems,
      selectedCategoryId: identical(selectedCategoryId, _sentinel)
          ? this.selectedCategoryId
          : selectedCategoryId as String?,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

const Object _sentinel = Object();

final catalogNotifierProvider = NotifierProvider<CatalogNotifier, CatalogState>(
  CatalogNotifier.new,
);

/// Manages product catalog, categories, price lists, customers, and search filters.
class CatalogNotifier extends Notifier<CatalogState> {
  @override
  CatalogState build() => const CatalogState();

  CatalogRepository get _catalogRepo => ref.read(catalogRepositoryProvider);

  Future<Map<StoreBusinessType, List<String>>> _loadAllUnitsByType() async {
    final lists = await Future.wait([
      for (final type in StoreBusinessType.values)
        _catalogRepo.fetchUnits(businessType: type),
    ]);
    return {
      for (var i = 0; i < StoreBusinessType.values.length; i++)
        StoreBusinessType.values[i]: lists[i],
    };
  }

  Future<void> loadInitial(UserSession session) async {
    final results = await Future.wait([
      _catalogRepo.fetchPriceLists(session: session),
      _catalogRepo.fetchCategories(session: session),
      _catalogRepo.fetchProducts(session: session),
      _catalogRepo.fetchCustomers(session: session),
      _loadAllUnitsByType(),
      ref
          .read(sessionPreferencesProvider)
          .loadFavoriteProductIds(session.shop.id),
      ref
          .read(sessionPreferencesProvider)
          .loadPriceReviewItems(session.shop.id),
    ]);

    state = CatalogState(
      priceLists: results[0] as List<PriceListInfo>,
      categories: results[1] as List<Category>,
      products: results[2] as List<Product>,
      customers: results[3] as List<Customer>,
      unitsByType: results[4] as Map<StoreBusinessType, List<String>>,
      favoriteProductIds: results[5] as List<String>,
      priceReviewItems: results[6] as Map<String, PriceReviewItem>,
    );
  }

  Future<void> markProductsForPriceReview(List<PriceReviewItem> items) async {
    if (items.isEmpty) return;
    final next = Map<String, PriceReviewItem>.from(state.priceReviewItems);
    for (final item in items) {
      if (item.previousCostPrice == item.newCostPrice) continue;
      next[item.productId] = item;
    }
    state = state.copyWith(priceReviewItems: next);
    final session = ref.read(authNotifierProvider).session;
    if (session != null) {
      await ref
          .read(sessionPreferencesProvider)
          .savePriceReviewItems(session.shop.id, next);
    }
  }

  Future<void> clearPriceReview(String productId) async {
    if (!state.priceReviewItems.containsKey(productId)) return;
    final next = Map<String, PriceReviewItem>.from(state.priceReviewItems)
      ..remove(productId);
    state = state.copyWith(priceReviewItems: next);
    final session = ref.read(authNotifierProvider).session;
    if (session != null) {
      await ref
          .read(sessionPreferencesProvider)
          .savePriceReviewItems(session.shop.id, next);
    }
  }

  Future<void> clearAllPriceReviews() async {
    if (state.priceReviewItems.isEmpty) return;
    state = state.copyWith(priceReviewItems: const {});
    final session = ref.read(authNotifierProvider).session;
    if (session != null) {
      await ref
          .read(sessionPreferencesProvider)
          .savePriceReviewItems(session.shop.id, const {});
    }
  }

  Future<void> toggleFavoriteProduct(String productId) async {
    final current = List<String>.from(state.favoriteProductIds);
    if (current.contains(productId)) {
      current.remove(productId);
    } else {
      current.add(productId);
    }
    state = state.copyWith(favoriteProductIds: current);
    final session = ref.read(authNotifierProvider).session;
    if (session != null) {
      await ref
          .read(sessionPreferencesProvider)
          .saveFavoriteProductIds(session.shop.id, current);
    }
  }

  Future<void> refreshCatalog({UserSession? session}) async {
    final activeSession = session ?? ref.read(authNotifierProvider).session;
    if (activeSession == null) return;
    final results = await Future.wait([
      _catalogRepo.fetchProducts(session: activeSession),
      _catalogRepo.fetchCustomers(session: activeSession),
      _catalogRepo.fetchCategories(session: activeSession),
      _loadAllUnitsByType(),
    ]);
    state = state.copyWith(
      products: results[0] as List<Product>,
      customers: results[1] as List<Customer>,
      categories: results[2] as List<Category>,
      unitsByType: results[3] as Map<StoreBusinessType, List<String>>,
    );
  }

  Future<String?> updateProductPhoto(String productId, String? photo) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return 'အကောင့်ဝင်ရန် လိုအပ်ပါသည်။';
    try {
      await _catalogRepo.updateProductPhoto(
        session: session,
        productId: productId,
        photoBase64: photo,
      );
      await refreshCatalog(session: session);
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'ပစ္စည်းပုံ သိမ်း၍မရပါ။';
    }
  }

  Future<({Category? category, String? error})> createCategory(
    String name,
  ) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return (category: null, error: 'အသုံးပြုသူ အချက်အလက် မရှိပါ။');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return (category: null, error: 'အမျိုးအစားအမည် ထည့်ပါ။');
    }
    if (state.categories.any(
      (c) => c.name.trim().toLowerCase() == trimmed.toLowerCase(),
    )) {
      return (
        category: null,
        error: '"$trimmed" အမျိုးအစား ရှိပြီးသား ဖြစ်ပါသည်။',
      );
    }
    try {
      final created = await _catalogRepo.createCategory(
        session: session,
        name: trimmed,
      );
      state = state.copyWith(categories: [...state.categories, created]);
      return (category: created, error: null);
    } on PosException catch (e) {
      return (category: null, error: e.message);
    } catch (_) {
      return (category: null, error: 'အမျိုးအစား ဖန်တီး၍ မရပါ။');
    }
  }

  Future<String?> deleteCategory(String categoryId) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return 'အသုံးပြုသူ အချက်အလက် မရှိပါ။';
    }
    if (!session.role.canManageCatalogAndStock) {
      return 'အမျိုးအစား ဖျက်ရန် ခွင့်ပြုချက် မရှိပါ။';
    }
    try {
      await _catalogRepo.deleteCategory(
        session: session,
        categoryId: categoryId,
      );
      final updatedProducts = await _catalogRepo.fetchProducts(session: session);
      final updatedCategories = state.categories
          .where((c) => c.id != categoryId)
          .toList();
      state = state.copyWith(
        categories: updatedCategories,
        products: updatedProducts,
        selectedCategoryId: state.selectedCategoryId == categoryId
            ? null
            : state.selectedCategoryId,
      );
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'အမျိုးအစား ဖျက်၍ မရပါ။';
    }
  }

  Future<({String? unitName, String? error})> createUnit({
    required StoreBusinessType businessType,
    required String name,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return (unitName: null, error: 'အသုံးပြုသူ အချက်အလက် မရှိပါ။');
    }
    if (!session.role.canManageCatalogAndStock) {
      return (unitName: null, error: 'ယူနစ် ထည့်ရန် ခွင့်ပြုချက် မရှိပါ။');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return (unitName: null, error: 'ယူနစ်အမည် ထည့်ပါ။');
    }
    final existing = state.unitsFor(businessType);
    if (existing.any((u) => u.trim().toLowerCase() == trimmed.toLowerCase())) {
      return (unitName: null, error: '"$trimmed" ယူနစ် ရှိပြီးသား ဖြစ်ပါသည်။');
    }
    try {
      await _catalogRepo.createUnit(businessType: businessType, name: trimmed);
      final refreshed = await _catalogRepo.fetchUnits(
        businessType: businessType,
      );
      state = state.copyWith(
        unitsByType: {...state.unitsByType, businessType: refreshed},
      );
      return (unitName: trimmed, error: null);
    } on PosException catch (e) {
      return (unitName: null, error: e.message);
    } catch (_) {
      return (unitName: null, error: 'ယူနစ် ထည့်၍ မရပါ။');
    }
  }

  Future<String?> deleteUnit({
    required StoreBusinessType businessType,
    required String name,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return 'အသုံးပြုသူ အချက်အလက် မရှိပါ။';
    }
    if (!session.role.canManageCatalogAndStock) {
      return 'ယူနစ် ဖျက်ရန် ခွင့်ပြုချက် မရှိပါ။';
    }
    try {
      await _catalogRepo.deleteUnit(businessType: businessType, name: name);
      final refreshed = await _catalogRepo.fetchUnits(
        businessType: businessType,
      );
      state = state.copyWith(
        unitsByType: {...state.unitsByType, businessType: refreshed},
      );
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'ယူနစ် ဖျက်၍ မရပါ။';
    }
  }

  Future<String?> restoreDefaultUnits(StoreBusinessType businessType) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      return 'အသုံးပြုသူ အချက်အလက် မရှိပါ။';
    }
    try {
      await _catalogRepo.restoreDefaultUnits(businessType: businessType);
      final refreshed = await _catalogRepo.fetchUnits(
        businessType: businessType,
      );
      state = state.copyWith(
        unitsByType: {...state.unitsByType, businessType: refreshed},
      );
      return null;
    } on PosException catch (e) {
      return e.message;
    } catch (_) {
      return 'မူလယူနစ်များ ပြန်ထည့်၍ မရပါ။';
    }
  }

  void setCategory(String? categoryId) {
    state = state.copyWith(selectedCategoryId: categoryId);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Future<Product> addProductBarcode({
    required String productId,
    required String barcode,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      throw StateError('No active session');
    }
    final updated = await _catalogRepo.addProductBarcode(
      session: session,
      productId: productId,
      barcode: barcode,
    );
    await refreshCatalog(session: session);
    return updated;
  }

  void reset() {
    state = const CatalogState();
  }
}
