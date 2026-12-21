import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    this.selectedCategoryId,
    this.searchQuery = '',
  });

  final List<PriceListInfo> priceLists;
  final List<Category> categories;
  final List<Product> products;
  final List<Customer> customers;
  final String? selectedCategoryId;
  final String searchQuery;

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
    Object? selectedCategoryId = _sentinel,
    String? searchQuery,
  }) {
    return CatalogState(
      priceLists: priceLists ?? this.priceLists,
      categories: categories ?? this.categories,
      products: products ?? this.products,
      customers: customers ?? this.customers,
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

  Future<void> loadInitial(UserSession session) async {
    final results = await Future.wait([
      _catalogRepo.fetchPriceLists(session: session),
      _catalogRepo.fetchCategories(session: session),
      _catalogRepo.fetchProducts(session: session),
      _catalogRepo.fetchCustomers(session: session),
    ]);

    state = CatalogState(
      priceLists: results[0] as List<PriceListInfo>,
      categories: results[1] as List<Category>,
      products: results[2] as List<Product>,
      customers: results[3] as List<Customer>,
    );
  }

  Future<void> refreshCatalog({UserSession? session}) async {
    final activeSession = session ?? ref.read(authNotifierProvider).session;
    if (activeSession == null) return;
    final results = await Future.wait([
      _catalogRepo.fetchProducts(session: activeSession),
      _catalogRepo.fetchCustomers(session: activeSession),
    ]);
    state = state.copyWith(
      products: results[0] as List<Product>,
      customers: results[1] as List<Customer>,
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
