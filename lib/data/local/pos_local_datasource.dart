import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/cart_entities.dart';
import '../../domain/entities/credit_entities.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/purchase_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shift_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/usecases/calculate_weighted_average_cost_usecase.dart';
import '../../domain/utils/phone_validator.dart';
import '../../domain/utils/uuid_generator.dart';
import 'app_database.dart';

class PendingSaleRecord {
  const PendingSaleRecord({
    required this.receipt,
    required this.priceListId,
    required this.idempotencyKey,
    required this.items,
    required this.payments,
    required this.tenderedTotal,
    this.customerId,
  });

  final SaleReceipt receipt;
  final String priceListId;
  final String idempotencyKey;
  final List<CartLine> items;
  final List<PaymentEntry> payments;
  final int tenderedTotal;
  final String? customerId;
}

class PosLocalDataSource {
  PosLocalDataSource(this._db);

  final AppDatabase _db;

  static int _toMoneyInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int _readMoney(QueryRow row, String column) {
    return _toMoneyInt(row.data[column]);
  }

  Future<void> replaceCatalog({
    List<PriceListInfo>? priceLists,
    List<Category>? categories,
    List<Product>? products,
    List<Customer>? customers,
  }) async {
    await _db.transaction(() async {
      await _replaceCatalogInTx(
        priceLists: priceLists,
        categories: categories,
        products: products,
        customers: customers,
      );
    });
  }

  Future<void> _replaceCatalogInTx({
    List<PriceListInfo>? priceLists,
    List<Category>? categories,
    List<Product>? products,
    List<Customer>? customers,
  }) async {
    if (priceLists != null) {
      await _db.customStatement('DELETE FROM price_lists');
      for (final pl in priceLists) {
        await _db.customStatement(
          'INSERT INTO price_lists (id, name, price_type, is_default) VALUES (?, ?, ?, ?)',
          [pl.id, pl.name, pl.priceType.apiValue, pl.isDefault ? 1 : 0],
        );
      }
    }
    if (categories != null) {
      await _db.customStatement('DELETE FROM categories');
      for (final cat in categories) {
        await _db.customStatement(
          'INSERT INTO categories (id, name) VALUES (?, ?)',
          [cat.id, cat.name],
        );
      }
    }
    if (products != null) {
      await _db.customStatement('DELETE FROM products');
      for (final p in products) {
        await _insertOrReplaceProduct(p);
      }
    }
    if (customers != null) {
      await _db.customStatement('DELETE FROM customers');
      for (final c in customers) {
        await _db.customStatement(
          'INSERT INTO customers (id, name, phone, credit_balance, credit_limit) VALUES (?, ?, ?, ?, ?)',
          [c.id, c.name, c.phone, c.creditBalance, c.creditLimit],
        );
      }
    }
  }

  Future<void> _insertOrReplaceProduct(Product p) async {
    final unitsJson = jsonEncode(
      p.units
          .map(
            (u) => {
              'id': u.id,
              'unitName': u.unitName,
              'conversionToBase': u.conversionToBase,
              'isBase': u.isBase,
              'retailPrice': u.retailPrice,
              'wholesalePrice': u.wholesalePrice,
            },
          )
          .toList(),
    );
    await _db.customStatement(
      '''
      INSERT OR REPLACE INTO products (
        id, sku, name, category_id, base_unit_name, barcodes_json, units_json,
        stock_on_hand, cost_price, low_stock_threshold, track_inventory, visual_key,
        photo_base64,
        variant_group_id, variant_group_name, variant_color, variant_size, variant_flavor,
        archived_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        p.id,
        p.sku,
        p.name,
        p.categoryId,
        p.baseUnitName,
        jsonEncode(p.barcodes),
        unitsJson,
        p.stockOnHand,
        p.costPrice,
        p.lowStockThreshold,
        p.trackInventory ? 1 : 0,
        p.visualKey,
        p.photoBase64,
        p.variant?.groupId,
        p.variant?.groupName,
        p.variant?.color,
        p.variant?.size,
        p.variant?.flavor,
        p.archivedAt?.toIso8601String(),
      ],
    );
  }

  Future<List<PriceListInfo>> getPriceLists() async {
    final rows = await _db.customSelect('SELECT * FROM price_lists').get();
    return rows
        .map(
          (r) => PriceListInfo(
            id: r.read<String>('id'),
            name: r.read<String>('name'),
            priceType: r.read<String>('price_type') == 'WHOLESALE'
                ? PriceTier.wholesale
                : PriceTier.retail,
            isDefault: r.read<int>('is_default') == 1,
          ),
        )
        .toList();
  }

  Future<List<Category>> getCategories() async {
    final rows = await _db.customSelect('SELECT * FROM categories').get();
    return rows
        .map(
          (r) =>
              Category(id: r.read<String>('id'), name: r.read<String>('name')),
        )
        .toList();
  }

  Future<void> upsertCategory(Category category) async {
    await _db.customStatement(
      'INSERT OR REPLACE INTO categories (id, name) VALUES (?, ?)',
      [category.id, category.name],
    );
  }

  Future<List<Customer>> getCustomers() async {
    final rows = await _db.customSelect('SELECT * FROM customers').get();
    return rows
        .map(
          (r) => Customer(
            id: r.read<String>('id'),
            name: r.read<String>('name'),
            phone: r.readNullable<String>('phone'),
            creditBalance: _readMoney(r, 'credit_balance'),
            creditLimit: _readMoney(r, 'credit_limit'),
          ),
        )
        .toList();
  }

  Future<void> upsertCustomer(Customer c) async {
    await _db.transaction(() async {
      await _db.customStatement(
        'INSERT OR REPLACE INTO customers (id, name, phone, credit_balance, credit_limit) VALUES (?, ?, ?, ?, ?)',
        [c.id, c.name, c.phone, c.creditBalance, c.creditLimit],
      );
    });
  }

  /// Active products only. Archived products stay in the database for sales
  /// history but are hidden from POS search and sale screens.
  Future<List<Product>> getProducts() async {
    final rows = await _db
        .customSelect('SELECT * FROM products WHERE archived_at IS NULL')
        .get();
    return rows.map(_rowToProduct).toList();
  }

  /// Every product, including archived ones.
  Future<List<Product>> getAllProducts() async {
    final rows = await _db.customSelect('SELECT * FROM products').get();
    return rows.map(_rowToProduct).toList();
  }

  ProductVariantInfo? _readVariantInfo(QueryRow r) {
    final groupId = r.readNullable<String>('variant_group_id');
    final groupName = r.readNullable<String>('variant_group_name');
    final color = r.readNullable<String>('variant_color');
    final size = r.readNullable<String>('variant_size');
    final flavor = r.readNullable<String>('variant_flavor');
    if (groupId == null &&
        groupName == null &&
        color == null &&
        size == null &&
        flavor == null) {
      return null;
    }
    return ProductVariantInfo(
      groupId: groupId,
      groupName: groupName,
      color: color,
      size: size,
      flavor: flavor,
    );
  }

  Product _rowToProduct(QueryRow r) {
    final barcodes = (jsonDecode(
      r.read<String>('barcodes_json'),
    ) as List<dynamic>).cast<String>();
    final rawUnits = (jsonDecode(r.read<String>('units_json')) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    return Product(
      id: r.read<String>('id'),
      sku: r.read<String>('sku'),
      name: r.read<String>('name'),
      categoryId: r.readNullable<String>('category_id'),
      baseUnitName: r.read<String>('base_unit_name'),
      barcodes: barcodes,
      stockOnHand: r.read<double>('stock_on_hand'),
      costPrice: _readMoney(r, 'cost_price'),
      lowStockThreshold: r.read<double>('low_stock_threshold'),
      trackInventory: r.read<int>('track_inventory') == 1,
      visualKey: r.read<String>('visual_key'),
      photoBase64: r.readNullable<String>('photo_base64'),
      variant: _readVariantInfo(r),
      archivedAt: _readArchivedAt(r),
      units: rawUnits
          .map(
            (u) => ProductUnit(
              id: u['id'] as String,
              unitName: u['unitName'] as String,
              conversionToBase: (u['conversionToBase'] as num).toDouble(),
              isBase: u['isBase'] as bool,
              retailPrice: _toMoneyInt(u['retailPrice']),
              wholesalePrice: _toMoneyInt(u['wholesalePrice']),
            ),
          )
          .toList(),
    );
  }

  DateTime? _readArchivedAt(QueryRow r) {
    final raw = r.readNullable<String>('archived_at');
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  Future<void> setProductArchived(
    String productId, {
    required bool archived,
  }) async {
    await _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT id FROM products WHERE id = ? LIMIT 1',
            variables: [Variable.withString(productId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('ပစ္စည်း မတွေ့ပါ။');
      }
      await _db.customStatement(
        'UPDATE products SET archived_at = ? WHERE id = ?',
        [archived ? DateTime.now().toIso8601String() : null, productId],
      );
    });
  }

  /// Permanently removes a product. Only allowed when stock is zero and the
  /// product has never been sold.
  Future<void> deleteProductLocalPermanently(String productId) async {
    await _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM products WHERE id = ? LIMIT 1',
            variables: [Variable.withString(productId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('ပစ္စည်း မတွေ့ပါ။');
      }
      final product = _rowToProduct(rows.first);
      if (product.stockOnHand != 0) {
        throw const PosException(
          'Stock ကျန်နေသေးသဖြင့် အပြီးမဖျက်နိုင်ပါ။ Stock ကို 0 ဖြစ်အောင် အရင်ညှိပါ။',
          code: 'PRODUCT_HAS_STOCK',
        );
      }
      final salesRows = await _db
          .customSelect(
            'SELECT COUNT(*) AS cnt FROM sales WHERE items_json LIKE ?',
            variables: [
              Variable.withString('%"productId":"$productId"%'),
            ],
          )
          .get();
      final saleCount = salesRows.first.read<int>('cnt');
      if (saleCount > 0) {
        throw const PosException(
          'ဤပစ္စည်းသည် အရောင်းမှတ်တမ်းရှိသဖြင့် အပြီးမဖျက်နိုင်ပါ။ Archive လုပ်ပါ။',
          code: 'PRODUCT_HAS_SALES',
        );
      }
      await _db.customStatement(
        'DELETE FROM products WHERE id = ?',
        [productId],
      );
    });
  }

  Future<void> _assertUniqueSkuAndBarcodeInTx({
    required String sku,
    required List<String> barcodes,
    String? excludeProductId,
  }) async {
    final dupSku = excludeProductId == null
        ? await _db
              .customSelect(
                'SELECT id FROM products WHERE LOWER(sku) = ?',
                variables: [Variable.withString(sku.trim().toLowerCase())],
              )
              .get()
        : await _db
              .customSelect(
                'SELECT id FROM products WHERE LOWER(sku) = ? AND id != ?',
                variables: [
                  Variable.withString(sku.trim().toLowerCase()),
                  Variable.withString(excludeProductId),
                ],
              )
              .get();
    if (dupSku.isNotEmpty) {
      throw const PosException(
        'ဤ SKU ဖြင့် ပစ္စည်းရှိပြီးသား ဖြစ်နေပါသည်။',
        code: 'DUPLICATE_SKU',
      );
    }

    final existingProducts = await getProducts();
    final usedBarcodes = existingProducts
        .where((p) => excludeProductId == null || p.id != excludeProductId)
        .expand((p) => p.barcodes)
        .map((b) => b.trim().toLowerCase())
        .where((b) => b.isNotEmpty)
        .toSet();
    for (final code in barcodes) {
      final normalized = code.trim().toLowerCase();
      if (normalized.isNotEmpty && usedBarcodes.contains(normalized)) {
        throw PosException(
          'Barcode "$code" ကို အခြားပစ္စည်း/Variant တွင် အသုံးပြုပြီးသား ဖြစ်နေပါသည်။',
          code: 'DUPLICATE_BARCODE',
        );
      }
    }
  }

  List<Map<String, dynamic>> _buildProductUnitsJson({
    required String baseUnitId,
    required String productId,
    required String baseUnitName,
    required int baseRetailPrice,
    required int baseWholesalePrice,
    required List<PackagingUnitInput> extraUnits,
  }) {
    final result = <Map<String, dynamic>>[
      {
        'id': baseUnitId,
        'unitName': baseUnitName.trim(),
        'conversionToBase': 1.0,
        'isBase': true,
        'retailPrice': baseRetailPrice,
        'wholesalePrice': baseWholesalePrice,
      },
    ];
    var seq = 1;
    for (final extra in extraUnits) {
      final name = extra.unitName.trim();
      if (name.isEmpty || extra.conversionToBase <= 1) continue;
      final retail =
          extra.retailPrice ??
          (baseRetailPrice * extra.conversionToBase).round();
      final wholesale =
          extra.wholesalePrice ??
          extra.retailPrice ??
          (baseWholesalePrice * extra.conversionToBase).round();
      final id = (extra.id != null && extra.id!.trim().isNotEmpty)
          ? extra.id!.trim()
          : 'u-$productId-pkg-${seq++}-${UuidGenerator.v7().substring(0, 6)}';
      result.add({
        'id': id,
        'unitName': name,
        'conversionToBase': extra.conversionToBase,
        'isBase': false,
        'retailPrice': retail,
        'wholesalePrice': wholesale,
      });
    }
    return result;
  }

  Future<void> _insertNewProductRowInTx({
    required String id,
    required String sku,
    required String name,
    required String? categoryId,
    required String baseUnitName,
    required List<String> barcodes,
    required int retailPrice,
    required int? wholesalePrice,
    required int costPrice,
    required double initialStock,
    required double lowStockThreshold,
    ProductVariantInfo? variant,
    List<PackagingUnitInput> extraUnits = const [],
  }) async {
    await _assertUniqueSkuAndBarcodeInTx(sku: sku, barcodes: barcodes);
    final unitId = 'u-$id';
    final unitsJson = _buildProductUnitsJson(
      baseUnitId: unitId,
      productId: id,
      baseUnitName: baseUnitName,
      baseRetailPrice: retailPrice,
      baseWholesalePrice: wholesalePrice ?? retailPrice,
      extraUnits: extraUnits,
    );
    await _db.customStatement(
      '''
      INSERT INTO products (
        id, sku, name, category_id, base_unit_name, barcodes_json, units_json,
        stock_on_hand, cost_price, low_stock_threshold, track_inventory, visual_key,
        variant_group_id, variant_group_name, variant_color, variant_size, variant_flavor
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        id,
        sku.trim(),
        name.trim(),
        categoryId,
        baseUnitName.trim(),
        jsonEncode(barcodes),
        jsonEncode(unitsJson),
        initialStock,
        costPrice,
        lowStockThreshold,
        1,
        'default',
        variant?.groupId,
        variant?.groupName,
        variant?.color,
        variant?.size,
        variant?.flavor,
      ],
    );
  }

  Future<void> updateProductPhoto(String productId, String? photoBase64) async {
    await _db.customStatement(
      'UPDATE products SET photo_base64 = ? WHERE id = ?',
      [photoBase64, productId],
    );
  }

  Future<String> updateLocalProduct(UpdateProductInput input) async {
    return _db.transaction(() async {
      final existingList = await getProducts();
      final existing = existingList.cast<Product?>().firstWhere(
        (p) => p?.id == input.productId,
        orElse: () => null,
      );
      if (existing == null) {
        throw const PosException('ပစ္စည်း မတွေ့ပါ။');
      }

      final name = input.name.trim();
      final sku = input.sku.trim();
      final baseUnitName = input.baseUnitName.trim();
      if (name.isEmpty) {
        throw const PosException('ပစ္စည်းအမည် ထည့်သွင်းပါ။');
      }
      if (sku.isEmpty) {
        throw const PosException('SKU ထည့်သွင်းပါ။');
      }
      if (baseUnitName.isEmpty) {
        throw const PosException('ယူနစ်အမည် ထည့်သွင်းပါ။');
      }
      if (input.retailPrice < 0) {
        throw const PosException('လက်လီဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။');
      }

      final cleanBarcodes = input.barcodes
          .map((b) => b.trim())
          .where((b) => b.isNotEmpty)
          .toSet()
          .toList();
      final barcodes = cleanBarcodes.isEmpty ? [sku] : cleanBarcodes;

      await _assertUniqueSkuAndBarcodeInTx(
        sku: sku,
        barcodes: barcodes,
        excludeProductId: input.productId,
      );

      final wholesalePrice = input.wholesalePrice ?? input.retailPrice;
      final List<Map<String, dynamic>> updatedUnits;
      if (input.extraUnits != null) {
        updatedUnits = _buildProductUnitsJson(
          baseUnitId: existing.defaultUnit.id,
          productId: existing.id,
          baseUnitName: baseUnitName,
          baseRetailPrice: input.retailPrice,
          baseWholesalePrice: wholesalePrice,
          extraUnits: input.extraUnits!,
        );
      } else {
        updatedUnits = existing.units.map((u) {
          if (u.isBase) {
            return {
              'id': u.id,
              'unitName': baseUnitName,
              'conversionToBase': u.conversionToBase,
              'isBase': true,
              'retailPrice': input.retailPrice,
              'wholesalePrice': wholesalePrice,
            };
          }
          return {
            'id': u.id,
            'unitName': u.unitName,
            'conversionToBase': u.conversionToBase,
            'isBase': false,
            'retailPrice': u.retailPrice,
            'wholesalePrice': u.wholesalePrice,
          };
        }).toList();
      }

      final newCostPrice = input.costPrice ?? existing.costPrice;
      final newPhoto = input.updatePhoto
          ? input.photoBase64
          : existing.photoBase64;

      await _db.customStatement(
        '''
        UPDATE products
        SET sku = ?, name = ?, category_id = ?, base_unit_name = ?,
            barcodes_json = ?, units_json = ?, cost_price = ?,
            low_stock_threshold = ?, photo_base64 = ?
        WHERE id = ?
        ''',
        [
          sku,
          name,
          input.categoryId,
          baseUnitName,
          jsonEncode(barcodes),
          jsonEncode(updatedUnits),
          newCostPrice,
          input.lowStockThreshold,
          newPhoto,
          input.productId,
        ],
      );

      final changes = <String>[];
      if (existing.name != name) {
        changes.add('အမည်: "${existing.name}" → "$name"');
      }
      if (existing.sku != sku) {
        changes.add('SKU: ${existing.sku} → $sku');
      }
      if (existing.baseUnitName != baseUnitName) {
        changes.add('ယူနစ်: ${existing.baseUnitName} → $baseUnitName');
      }
      if (existing.defaultUnit.retailPrice != input.retailPrice) {
        changes.add(
          'လက်လီဈေး: ${existing.defaultUnit.retailPrice} → ${input.retailPrice}',
        );
      }
      if (existing.defaultUnit.wholesalePrice != wholesalePrice) {
        changes.add(
          'လက်ကားဈေး: ${existing.defaultUnit.wholesalePrice} → $wholesalePrice',
        );
      }
      if (existing.costPrice != newCostPrice) {
        changes.add('အရင်းဈေး: ${existing.costPrice} → $newCostPrice');
      }
      if (existing.lowStockThreshold != input.lowStockThreshold) {
        changes.add(
          'Low-stock: ${existing.lowStockThreshold} → ${input.lowStockThreshold}',
        );
      }
      if (existing.barcodes.join(',') != barcodes.join(',')) {
        changes.add('Barcode: ${barcodes.join(', ')}');
      }
      if (existing.categoryId != input.categoryId) {
        changes.add('အမျိုးအစား ပြောင်းလဲသည်');
      }
      if (input.updatePhoto && existing.photoBase64 != newPhoto) {
        changes.add(newPhoto == null ? 'ပုံ ဖယ်ရှားသည်' : 'ပုံ ပြင်ဆင်သည်');
      }
      if (input.extraUnits != null) {
        final oldPkg = existing.secondaryUnits
            .map((u) => '${u.unitName}=${u.conversionToBase}')
            .join(',');
        final newPkgList = updatedUnits
            .where((u) => u['isBase'] != true)
            .toList();
        final newPkg = newPkgList
            .map((u) => '${u['unitName']}=${u['conversionToBase']}')
            .join(',');
        if (oldPkg != newPkg) {
          if (newPkgList.isEmpty) {
            changes.add('ဖာ/ကတ် ယူနစ် ဖယ်ရှားသည်');
          } else {
            final label = newPkgList
                .map((u) {
                  final conv = (u['conversionToBase'] as num).toDouble();
                  final convStr = conv == conv.roundToDouble()
                      ? conv.toInt().toString()
                      : conv.toString();
                  return '1 ${u['unitName']} = $convStr $baseUnitName';
                })
                .join(', ');
            changes.add('ထုပ်ပိုးယူနစ်: $label');
          }
        }
      }

      if (changes.isEmpty) {
        return '$name ($sku) အချက်အလက် ပြန်လည်သိမ်းဆည်းသည်';
      }
      return '$name ($sku) — ${changes.join(' | ')}';
    });
  }

  Future<List<StockMovement>> getStockMovementsForProduct(
    String productId, {
    int limit = 200,
  }) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM stock_movements WHERE product_id = ? ORDER BY created_at DESC LIMIT ?',
          variables: [
            Variable.withString(productId),
            Variable.withInt(limit),
          ],
        )
        .get();
    return rows
        .map(
          (r) => StockMovement(
            id: r.read<String>('id'),
            productName: r.read<String>('product_name'),
            sku: r.read<String>('sku'),
            baseUnitName: r.read<String>('base_unit_name'),
            movementType: r.read<String>('movement_type'),
            qtyChange: r.read<double>('qty_change'),
            balanceAfter: r.read<double>('balance_after'),
            note: r.readNullable<String>('note'),
            createdBy: r.read<String>('created_by'),
            syncStatus: SyncStatus.fromApi(r.read<String>('sync_status')),
            createdAt: DateTime.parse(r.read<String>('created_at')),
          ),
        )
        .toList();
  }

  Future<void> createLocalProduct(CreateProductInput input) async {
    await _db.transaction(() async {
      if (input.hasVariantList) {
        final groupId = input.variantGroupId?.trim().isNotEmpty == true
            ? input.variantGroupId!.trim()
            : 'grp-${UuidGenerator.v7()}';
        final baseName = input.name.trim();
        for (final v in input.variants) {
          final id = 'prod-local-${UuidGenerator.v7()}';
          final summary = v.summaryLabel;
          final fullName = summary.isNotEmpty
              ? '$baseName ($summary)'
              : baseName;
          final sku = v.sku.trim();
          final barcodes = v.barcode?.trim().isNotEmpty == true
              ? [v.barcode!.trim()]
              : [sku];
          await _insertNewProductRowInTx(
            id: id,
            sku: sku,
            name: fullName,
            categoryId: input.categoryId,
            baseUnitName: input.baseUnitName,
            barcodes: barcodes,
            retailPrice: v.retailPrice,
            wholesalePrice: v.wholesalePrice,
            costPrice: v.costPrice > 0 ? v.costPrice : input.costPrice,
            initialStock: v.initialStock,
            lowStockThreshold: input.lowStockThreshold,
            extraUnits: input.extraUnits,
            variant: ProductVariantInfo(
              groupId: groupId,
              groupName: baseName,
              color: v.color?.trim().isNotEmpty == true
                  ? v.color!.trim()
                  : null,
              size: v.size?.trim().isNotEmpty == true ? v.size!.trim() : null,
              flavor: v.flavor?.trim().isNotEmpty == true
                  ? v.flavor!.trim()
                  : null,
            ),
          );
          if (input.photoBase64 != null) {
            await _db.customStatement(
              'UPDATE products SET photo_base64 = ? WHERE id = ?',
              [input.photoBase64, id],
            );
          }
        }
        return;
      }

      final id = 'prod-local-${UuidGenerator.v7()}';
      final sku = input.sku.trim();
      final barcodes = input.barcode?.trim().isNotEmpty == true
          ? [input.barcode!.trim()]
          : [sku];
      final hasVariantMeta =
          (input.variantGroupId?.trim().isNotEmpty ?? false) ||
          (input.variantColor?.trim().isNotEmpty ?? false) ||
          (input.variantSize?.trim().isNotEmpty ?? false) ||
          (input.variantFlavor?.trim().isNotEmpty ?? false);

      await _insertNewProductRowInTx(
        id: id,
        sku: sku,
        name: input.name,
        categoryId: input.categoryId,
        baseUnitName: input.baseUnitName,
        barcodes: barcodes,
        retailPrice: input.retailPrice,
        wholesalePrice: input.wholesalePrice,
        costPrice: input.costPrice,
        initialStock: input.initialStock,
        lowStockThreshold: input.lowStockThreshold,
        extraUnits: input.extraUnits,
        variant: hasVariantMeta
            ? ProductVariantInfo(
                groupId: input.variantGroupId,
                groupName: input.variantGroupName ?? input.name.trim(),
                color: input.variantColor,
                size: input.variantSize,
                flavor: input.variantFlavor,
              )
            : null,
      );
      if (input.photoBase64 != null) {
        await _db.customStatement(
          'UPDATE products SET photo_base64 = ? WHERE id = ?',
          [input.photoBase64, id],
        );
      }
    });
  }

  Future<void> addVariantToLocalProduct({
    required String baseProductId,
    required ProductVariantDraft variant,
    String? baseProductColor,
    String? baseProductSize,
    String? baseProductFlavor,
  }) async {
    await _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM products WHERE id = ? LIMIT 1',
            variables: [Variable.withString(baseProductId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('မူရင်းပစ္စည်း မတွေ့ပါ။');
      }
      final base = _rowToProduct(rows.first);
      final groupId = base.variant?.groupId?.trim().isNotEmpty == true
          ? base.variant!.groupId!.trim()
          : 'grp-${UuidGenerator.v7()}';
      final groupName = base.displayGroupName;

      // Ensure the base product is linked to the variant group too.
      final nextBaseColor =
          base.variant?.color ??
          (baseProductColor?.trim().isNotEmpty == true
              ? baseProductColor!.trim()
              : null);
      final nextBaseSize =
          base.variant?.size ??
          (baseProductSize?.trim().isNotEmpty == true
              ? baseProductSize!.trim()
              : null);
      final nextBaseFlavor =
          base.variant?.flavor ??
          (baseProductFlavor?.trim().isNotEmpty == true
              ? baseProductFlavor!.trim()
              : null);
      final baseSummary = [
        ?nextBaseColor,
        ?nextBaseSize,
        ?nextBaseFlavor,
      ].join(' • ');
      final nextBaseName =
          (base.variant?.groupId == null && baseSummary.isNotEmpty)
          ? '$groupName ($baseSummary)'
          : base.name;

      await _db.customStatement(
        '''
        UPDATE products
        SET name = ?,
            variant_group_id = ?,
            variant_group_name = ?,
            variant_color = ?,
            variant_size = ?,
            variant_flavor = ?
        WHERE id = ?
        ''',
        [
          nextBaseName,
          groupId,
          groupName,
          nextBaseColor,
          nextBaseSize,
          nextBaseFlavor,
          base.id,
        ],
      );

      final id = 'prod-local-${UuidGenerator.v7()}';
      final sku = variant.sku.trim();
      final barcodes = variant.barcode?.trim().isNotEmpty == true
          ? [variant.barcode!.trim()]
          : [sku];
      final summary = variant.summaryLabel;
      final fullName = summary.isNotEmpty ? '$groupName ($summary)' : groupName;

      await _insertNewProductRowInTx(
        id: id,
        sku: sku,
        name: fullName,
        categoryId: base.categoryId,
        baseUnitName: base.baseUnitName,
        barcodes: barcodes,
        retailPrice: variant.retailPrice,
        wholesalePrice: variant.wholesalePrice,
        costPrice: variant.costPrice > 0 ? variant.costPrice : base.costPrice,
        initialStock: variant.initialStock,
        lowStockThreshold: 5,
        variant: ProductVariantInfo(
          groupId: groupId,
          groupName: groupName,
          color: variant.color?.trim().isNotEmpty == true
              ? variant.color!.trim()
              : null,
          size: variant.size?.trim().isNotEmpty == true
              ? variant.size!.trim()
              : null,
          flavor: variant.flavor?.trim().isNotEmpty == true
              ? variant.flavor!.trim()
              : null,
        ),
      );
    });
  }

  Future<SaleReceipt> recordLocalSale({
    required UserSession session,
    required PriceTier priceTier,
    required String priceListId,
    required List<CartLine> items,
    required int orderDiscount,
    required int taxAmount,
    required int grandTotal,
    required List<PaymentEntry> payments,
    required int tenderedTotal,
    String? receiptId,
    required String idempotencyKey,
    String? customerId,
    String? customerName,
    SyncStatus syncStatus = SyncStatus.pending,
    SaleReceipt? serverOverride,
  }) async {
    final effectiveReceiptId =
        receiptId ??
        (UuidGenerator.isValidUuid(idempotencyKey)
            ? idempotencyKey
            : UuidGenerator.v7());
    if (!UuidGenerator.isValidUuid(effectiveReceiptId)) {
      throw const PosException(
        'ဘောင်ချာ UUID ပုံစံ မှားယွင်းနေပါသည်။',
        code: 'INVALID_UUID',
      );
    }

    return _db.transaction(() async {
      final duplicateRows = await _db
          .customSelect(
            'SELECT id FROM sales WHERE id = ? OR idempotency_key = ? LIMIT 1',
            variables: [
              Variable.withString(effectiveReceiptId),
              Variable.withString(idempotencyKey),
            ],
          )
          .get();
      if (duplicateRows.isNotEmpty) {
        throw const PosException(
          'ဤဘောင်ချာ UUID ဖြင့် အရောင်းမှတ်တမ်း ရှိပြီးသားဖြစ်ပါသည်။',
          code: 'DUPLICATE_SALE',
        );
      }

      final openShiftRows = await _db
          .customSelect(
            "SELECT id FROM shifts WHERE counter_id = ? AND status = 'OPEN' LIMIT 1",
            variables: [Variable.withString(session.counter.id)],
          )
          .get();
      if (serverOverride == null && openShiftRows.isEmpty) {
        throw const PosException(
          'အရောင်းမပြုလုပ်မီ ဆိုင်း (Shift) ဖွင့်ထားရန် လိုအပ်ပါသည်။',
          code: 'SHIFT_NOT_OPEN',
        );
      }
      final activeShiftId = openShiftRows.isNotEmpty
          ? openShiftRows.first.read<String>('id')
          : null;

      final products = await getProducts();
      final byId = {for (final p in products) p.id: p};

      // One product can be in the cart with different units. Add the base
      // quantity of each product first, so the stock check and deduction use
      // the total quantity of that product.
      final deductionByProduct = <String, double>{};
      for (final line in items) {
        final current = byId[line.product.id];
        if (current == null || !current.trackInventory) continue;
        deductionByProduct.update(
          current.id,
          (total) => total + line.baseQty,
          ifAbsent: () => line.baseQty,
        );
      }

      if (serverOverride == null && !session.counter.allowNegativeStock) {
        for (final entry in deductionByProduct.entries) {
          final current = byId[entry.key];
          final currentQty = current?.stockOnHand ?? 0;
          if (currentQty < entry.value) {
            throw PosException(
              '${current!.name} လက်ကျန်မလုံလောက်ပါ။',
              code: 'INSUFFICIENT_STOCK',
            );
          }
        }
      }

      for (final entry in deductionByProduct.entries) {
        final current = byId[entry.key];
        if (current == null || !current.trackInventory) continue;
        final rawBalance = current.stockOnHand - entry.value;
        final nextBalance = session.counter.allowNegativeStock
            ? rawBalance
            : rawBalance.clamp(0.0, double.infinity);
        await _db.customStatement(
          'UPDATE products SET stock_on_hand = ? WHERE id = ?',
          [nextBalance, current.id],
        );
        await _db.customStatement(
          '''
          INSERT INTO stock_movements (
            id, product_id, product_name, sku, base_unit_name, movement_type,
            qty_change, balance_after, note, created_by, sync_status, created_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            'mov-${UuidGenerator.v7()}',
            current.id,
            current.name,
            current.sku,
            current.baseUnitName,
            'SALE',
            -entry.value,
            nextBalance,
            null,
            session.fullName,
            syncStatus.apiValue,
            DateTime.now().toIso8601String(),
          ],
        );
      }

      final now = DateTime.now();
      final existingSales = await _db
          .customSelect('SELECT COUNT(*) AS cnt FROM sales')
          .get();
      final seq = existingSales.first.read<int>('cnt') + 1001;
      final datePart =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

      final subtotal = items.fold<int>(0, (s, l) => s + l.netTotal);
      final itemDiscountsTotal = items.fold<int>(
        0,
        (s, l) => s + l.discountAmount,
      );
      final nonCashTotal = payments
          .where((p) => p.method != PaymentMethod.cash)
          .fold<int>(0, (s, p) => s + p.amount);
      if (serverOverride == null && nonCashTotal > grandTotal) {
        throw const PosException(
          'အမ်းငွေတွက်ချက်မှုကို ငွေသားပေးချေမှုအတွက်သာ သတ်မှတ်ထားပါသည်။',
          code: 'NON_CASH_OVERPAYMENT',
        );
      }
      final hasCashPayment = payments.any(
        (p) => p.method == PaymentMethod.cash,
      );
      final cashTendered = (tenderedTotal - nonCashTotal).clamp(
        0,
        tenderedTotal,
      );
      final changeAmount = hasCashPayment && cashTendered > 0
          ? (tenderedTotal - grandTotal).clamp(0, cashTendered)
          : 0;

      final receipt =
          serverOverride ??
          SaleReceipt(
            id: effectiveReceiptId,
            invoiceNumber: 'INV-${session.counter.code}-$datePart-$seq',
            createdAt: now,
            shopName: session.shop.name,
            counterName: session.counter.name,
            counterCode: session.counter.code,
            cashierName: session.fullName,
            priceTier: priceTier,
            items: items.map(ReceiptLine.fromCartLine).toList(),
            subtotal: subtotal,
            itemDiscountsTotal: itemDiscountsTotal,
            orderDiscount: orderDiscount,
            taxAmount: taxAmount,
            totalAmount: grandTotal,
            payments: payments,
            paidAmount: tenderedTotal,
            changeAmount: changeAmount,
            customerName: customerName,
            syncStatus: syncStatus,
          );

      await _insertSaleRow(
        receipt: receipt,
        branchId: session.counter.id,
        idempotencyKey: idempotencyKey,
        customerId: customerId,
        priceListId: priceListId,
        items: items,
        shiftId: activeShiftId,
      );

      final creditPortion = payments
          .where((p) => p.method == PaymentMethod.credit)
          .fold<int>(0, (sum, p) => sum + p.amount);
      if (creditPortion > 0 && customerId != null) {
        await _applyCustomerCreditInTx(
          customerId: customerId,
          delta: creditPortion,
          type: CreditTransactionType.creditSale,
          saleId: receipt.id,
          invoiceNumber: receipt.invoiceNumber,
          actorUserId: session.userId,
          actorName: session.fullName,
          createdAt: now,
        );
      }

      return receipt;
    });
  }

  Future<void> _insertSaleRow({
    required SaleReceipt receipt,
    required String branchId,
    required String idempotencyKey,
    required String? customerId,
    required String priceListId,
    required List<CartLine> items,
    String? shiftId,
  }) async {
    final itemsJson = jsonEncode(
      items
          .map(
            (l) => {
              'productId': l.product.id,
              'productUnitId': l.unit.id,
              'productName': l.product.name,
              'unitName': l.unit.unitName,
              'qty': l.qty,
              'unitPrice': l.unitPrice,
              'discountAmount': l.discountAmount,
              'lineTotal': l.netTotal,
              'costTotal': (l.baseQty * l.product.costPrice).round(),
            },
          )
          .toList(),
    );
    final paymentsJson = jsonEncode(
      receipt.payments
          .map(
            (p) => {
              'method': p.method.apiValue,
              'amount': p.amount,
              'referenceNo': p.referenceNo,
            },
          )
          .toList(),
    );

    await _db.customStatement(
      '''
      INSERT INTO sales (
        id, invoice_number, idempotency_key, branch_id, branch_name, branch_code,
        shop_name, cashier_name, customer_id, customer_name, price_list_id,
        price_tier, subtotal, item_discounts_total, order_discount, tax_amount,
        total_amount, paid_amount, change_amount, items_json, payments_json,
        sync_status, sync_error, status, status_reason, status_updated_at, approved_by_name,
        shift_id, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        receipt.id,
        receipt.invoiceNumber,
        idempotencyKey,
        branchId,
        receipt.counterName,
        receipt.counterCode,
        receipt.shopName,
        receipt.cashierName,
        customerId,
        receipt.customerName,
        priceListId,
        receipt.priceTier.apiValue,
        receipt.subtotal,
        receipt.itemDiscountsTotal,
        receipt.orderDiscount,
        receipt.taxAmount,
        receipt.totalAmount,
        receipt.paidAmount,
        receipt.changeAmount,
        itemsJson,
        paymentsJson,
        receipt.syncStatus.apiValue,
        receipt.syncError,
        receipt.status.apiValue,
        receipt.statusReason,
        receipt.statusUpdatedAt?.toIso8601String(),
        receipt.approvedByName,
        shiftId,
        receipt.createdAt.toIso8601String(),
      ],
    );
  }

  Future<void> cacheServerSales(
    List<SaleReceipt> sales, {
    required String branchId,
  }) async {
    await _db.transaction(() async {
      // Preserve local pending sales while refreshing synced history.
      await _db.customStatement(
        "DELETE FROM sales WHERE sync_status = 'SYNCED'",
      );
      for (final sale in sales) {
        final itemsJson = jsonEncode(
          sale.items
              .map(
                (l) => {
                  'productId': l.productId,
                  'productUnitId': '',
                  'productName': l.productName,
                  'unitName': l.unitName,
                  'qty': l.qty,
                  'unitPrice': l.unitPrice,
                  'discountAmount': l.discountAmount,
                  'lineTotal': l.lineTotal,
                },
              )
              .toList(),
        );
        final paymentsJson = jsonEncode(
          sale.payments
              .map(
                (p) => {
                  'method': p.method.apiValue,
                  'amount': p.amount,
                  'referenceNo': p.referenceNo,
                },
              )
              .toList(),
        );
        await _db.customStatement(
          '''
          INSERT OR REPLACE INTO sales (
            id, invoice_number, idempotency_key, branch_id, branch_name, branch_code,
            shop_name, cashier_name, customer_id, customer_name, price_list_id,
            price_tier, subtotal, item_discounts_total, order_discount, tax_amount,
            total_amount, paid_amount, change_amount, items_json, payments_json,
            sync_status, created_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            sale.id,
            sale.invoiceNumber,
            sale.id,
            branchId,
            sale.counterName,
            sale.counterCode,
            sale.shopName,
            sale.cashierName,
            null,
            sale.customerName,
            'pl-retail',
            sale.priceTier.apiValue,
            sale.subtotal,
            sale.itemDiscountsTotal,
            sale.orderDiscount,
            sale.taxAmount,
            sale.totalAmount,
            sale.paidAmount,
            sale.changeAmount,
            itemsJson,
            paymentsJson,
            SyncStatus.synced.apiValue,
            sale.createdAt.toIso8601String(),
          ],
        );
      }
    });
  }

  Future<List<SaleReceipt>> getSalesHistory() async {
    final rows = await _db
        .customSelect('SELECT * FROM sales ORDER BY created_at DESC')
        .get();
    return rows.map(_rowToSaleReceipt).toList();
  }

  Future<List<PendingSaleRecord>> getPendingSales({
    bool includeNeedsAttention = false,
  }) async {
    return _db.transaction(() async {
      final whereClause = includeNeedsAttention
          ? "sync_status IN ('PENDING', 'NEEDS_ATTENTION')"
          : "sync_status = 'PENDING'";
      final rows = await _db
          .customSelect(
            'SELECT * FROM sales WHERE $whereClause ORDER BY created_at ASC',
          )
          .get();
      final products = await getAllProducts();
      final productMap = {for (final p in products) p.id: p};

      return rows.map((r) {
        final receipt = _rowToSaleReceipt(r);
        final rawItems = (jsonDecode(
          r.read<String>('items_json'),
        ) as List<dynamic>).cast<Map<String, dynamic>>();
        final cartLines = <CartLine>[];
        for (final item in rawItems) {
          final product = productMap[item['productId'] as String];
          if (product == null) continue;
          final unitId = item['productUnitId'] as String? ?? '';
          final unit = product.units.firstWhere(
            (u) => u.id == unitId || u.unitName == item['unitName'],
            orElse: () => product.defaultUnit,
          );
          cartLines.add(
            CartLine(
              product: product,
              unit: unit,
              qty: (item['qty'] as num).toDouble(),
              unitPrice: _toMoneyInt(item['unitPrice']),
              discountAmount: _toMoneyInt(item['discountAmount']),
            ),
          );
        }
        return PendingSaleRecord(
          receipt: receipt,
          priceListId: r.read<String>('price_list_id'),
          idempotencyKey: r.read<String>('idempotency_key'),
          items: cartLines,
          payments: receipt.payments,
          tenderedTotal: receipt.paidAmount,
          customerId: r.readNullable<String>('customer_id'),
        );
      }).toList();
    });
  }

  Future<void> markSaleSynced(String localId, SaleReceipt serverReceipt) async {
    await _db.transaction(() async {
      await _db.customStatement(
        '''
        UPDATE sales
        SET id = ?, invoice_number = ?, sync_status = 'SYNCED', sync_error = NULL
        WHERE id = ?
        ''',
        [serverReceipt.id, serverReceipt.invoiceNumber, localId],
      );
    });
  }

  Future<void> markSaleIdSynced(String localId) async {
    await _db.transaction(() async {
      await _db.customStatement(
        '''
        UPDATE sales
        SET sync_status = 'SYNCED', sync_error = NULL
        WHERE id = ?
        ''',
        [localId],
      );
    });
  }

  Future<void> markSaleNeedsAttention(
    String localId,
    String errorMessage,
  ) async {
    await _db.transaction(() async {
      await _db.customStatement(
        '''
        UPDATE sales
        SET sync_status = 'NEEDS_ATTENTION', sync_error = ?
        WHERE id = ?
        ''',
        [errorMessage.trim(), localId],
      );
    });
  }

  SaleReceipt _rowToSaleReceipt(QueryRow r) {
    final rawItems = (jsonDecode(r.read<String>('items_json')) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final rawPayments = (jsonDecode(
      r.read<String>('payments_json'),
    ) as List<dynamic>).cast<Map<String, dynamic>>();

    return SaleReceipt(
      id: r.read<String>('id'),
      invoiceNumber: r.read<String>('invoice_number'),
      createdAt: DateTime.parse(r.read<String>('created_at')),
      shopName: r.read<String>('shop_name'),
      counterName: r.read<String>('branch_name'),
      counterCode: r.read<String>('branch_code'),
      cashierName: r.read<String>('cashier_name'),
      priceTier: r.read<String>('price_tier') == 'WHOLESALE'
          ? PriceTier.wholesale
          : PriceTier.retail,
      items: rawItems
          .map(
            (i) => ReceiptLine(
              productId: i['productId'] as String,
              productName: i['productName'] as String,
              unitName: i['unitName'] as String,
              qty: (i['qty'] as num).toDouble(),
              unitPrice: _toMoneyInt(i['unitPrice']),
              discountAmount: _toMoneyInt(i['discountAmount']),
              lineTotal: _toMoneyInt(i['lineTotal']),
              costTotal: _toMoneyInt(i['costTotal']),
            ),
          )
          .toList(),
      subtotal: _readMoney(r, 'subtotal'),
      itemDiscountsTotal: _readMoney(r, 'item_discounts_total'),
      orderDiscount: _readMoney(r, 'order_discount'),
      taxAmount: _readMoney(r, 'tax_amount'),
      totalAmount: _readMoney(r, 'total_amount'),
      payments: rawPayments
          .map(
            (p) => PaymentEntry(
              method: PaymentMethod.fromApi(p['method'] as String),
              amount: _toMoneyInt(p['amount']),
              referenceNo: p['referenceNo'] as String?,
            ),
          )
          .toList(),
      paidAmount: _readMoney(r, 'paid_amount'),
      changeAmount: _readMoney(r, 'change_amount'),
      customerName: r.readNullable<String>('customer_name'),
      syncStatus: SyncStatus.fromApi(r.read<String>('sync_status')),
      syncError: r.readNullable<String>('sync_error'),
      status: SaleStatus.fromApi(
        r.readNullable<String>('status') ?? SaleStatus.completed.apiValue,
      ),
      statusReason: r.readNullable<String>('status_reason'),
      statusUpdatedAt: () {
        final raw = r.readNullable<String>('status_updated_at');
        return raw != null ? DateTime.tryParse(raw) : null;
      }(),
      approvedByName: r.readNullable<String>('approved_by_name'),
    );
  }

  Future<void> adjustLocalStock({
    required UserSession session,
    required String productId,
    required StockAdjustmentType movementType,
    required double qtyChange,
    String? note,
    SyncStatus syncStatus = SyncStatus.synced,
  }) async {
    await _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM products WHERE id = ?',
            variables: [Variable.withString(productId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('ပစ္စည်း မတွေ့ပါ။');
      }
      final product = _rowToProduct(rows.first);
      final next = product.stockOnHand + qtyChange;
      if (next < 0 && !session.counter.allowNegativeStock) {
        throw const PosException(
          'လက်ကျန် Stock 0 ထက် နည်း၍ မရပါ။',
          code: 'INSUFFICIENT_STOCK',
        );
      }

      await _db.customStatement(
        'UPDATE products SET stock_on_hand = ? WHERE id = ?',
        [next, productId],
      );

      final now = DateTime.now();
      final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

      await _db.customStatement(
        '''
        INSERT INTO stock_movements (
          id, product_id, product_name, sku, base_unit_name, movement_type,
          qty_change, balance_after, note, created_by, sync_status, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          'mov-${UuidGenerator.v7()}',
          product.id,
          product.name,
          product.sku,
          product.baseUnitName,
          movementType.apiValue,
          qtyChange,
          next,
          cleanNote,
          session.fullName,
          syncStatus.apiValue,
          now.toIso8601String(),
        ],
      );

      final sign = qtyChange > 0 ? '+' : '';
      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.stockAdjusted,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: product.sku,
          reason: cleanNote,
          details:
              '${product.name} (${movementType.label}: $sign${qtyChange == qtyChange.roundToDouble() ? qtyChange.toInt() : qtyChange} ${product.baseUnitName} → ကျန် ${next == next.roundToDouble() ? next.toInt() : next})',
          createdAt: now,
        ),
      );
    });
  }

  Future<void> updateLowStockThreshold(
    String productId,
    double threshold,
  ) async {
    if (threshold < 0) {
      throw const PosException('သတိပေးအဆင့်သည် 0 ထက် မနည်းရပါ။');
    }
    await _db.transaction(() async {
      await _db.customStatement(
        'UPDATE products SET low_stock_threshold = ? WHERE id = ?',
        [threshold, productId],
      );
    });
  }

  Future<InventorySnapshot> getInventorySnapshot() async {
    return _db.transaction(() async {
      final productRows = await _db
          .customSelect('SELECT * FROM products')
          .get();
      final items = productRows.map((r) {
        final barcodes = (jsonDecode(
          r.read<String>('barcodes_json'),
        ) as List<dynamic>).cast<String>();
        return InventoryItem(
          productId: r.read<String>('id'),
          sku: r.read<String>('sku'),
          name: r.read<String>('name'),
          baseUnitName: r.read<String>('base_unit_name'),
          qtyOnHand: r.read<double>('stock_on_hand'),
          lowStockThreshold: r.read<double>('low_stock_threshold'),
          costPrice: _readMoney(r, 'cost_price'),
          photoBase64: r.readNullable<String>('photo_base64'),
          barcodes: barcodes,
          variant: _readVariantInfo(r),
          archivedAt: _readArchivedAt(r),
        );
      }).toList();

      final movRows = await _db
          .customSelect(
            'SELECT * FROM stock_movements ORDER BY created_at DESC LIMIT 300',
          )
          .get();
      final movements = movRows
          .map(
            (r) => StockMovement(
              id: r.read<String>('id'),
              productName: r.read<String>('product_name'),
              sku: r.read<String>('sku'),
              baseUnitName: r.read<String>('base_unit_name'),
              movementType: r.read<String>('movement_type'),
              qtyChange: r.read<double>('qty_change'),
              balanceAfter: r.read<double>('balance_after'),
              note: r.readNullable<String>('note'),
              createdBy: r.read<String>('created_by'),
              syncStatus: SyncStatus.fromApi(r.read<String>('sync_status')),
              createdAt: DateTime.parse(r.read<String>('created_at')),
            ),
          )
          .toList();

      return InventorySnapshot(items: items, recentMovements: movements);
    });
  }

  Future<DailySalesSummary> getLocalDailySummary({
    DateTime? date,
    DateTime? endDate,
  }) async {
    final sales = await getSalesHistory();
    final rawStart = (date ?? DateTime.now()).toLocal();
    final rawEnd = (endDate ?? rawStart).toLocal();
    final startDay = DateTime(rawStart.year, rawStart.month, rawStart.day);
    final endDayCandidate = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
    final rangeStart = endDayCandidate.isBefore(startDay)
        ? endDayCandidate
        : startDay;
    final rangeEnd = endDayCandidate.isBefore(startDay)
        ? startDay
        : endDayCandidate;
    bool isInRange(DateTime dt) {
      final d = dt.toLocal();
      final day = DateTime(d.year, d.month, d.day);
      return !day.isBefore(rangeStart) && !day.isAfter(rangeEnd);
    }

    final daySales = sales.where((s) => isInRange(s.createdAt)).toList();

    int saleCount = 0;
    int subtotal = 0;
    int discount = 0;
    int tax = 0;
    int total = 0;
    int credit = 0;
    int cash = 0;
    int mobileWallet = 0;
    int card = 0;
    int bankTransfer = 0;
    int totalCost = 0;
    int voidedCount = 0;
    int voidedAmount = 0;
    int refundedCount = 0;
    int refundedAmount = 0;

    final productAgg = <String, _TopProductAgg>{};

    for (final s in daySales) {
      if (s.status == SaleStatus.voided) {
        voidedCount++;
        voidedAmount += s.totalAmount;
        continue;
      }
      if (s.status == SaleStatus.refunded) {
        refundedCount++;
        refundedAmount += s.totalAmount;
        continue;
      }

      saleCount++;
      subtotal += s.subtotal;
      discount += s.orderDiscount + s.itemDiscountsTotal;
      tax += s.taxAmount;
      total += s.totalAmount;

      for (final p in s.payments) {
        switch (p.method) {
          case PaymentMethod.cash:
            cash += p.amount;
          case PaymentMethod.mobileWallet:
            mobileWallet += p.amount;
          case PaymentMethod.card:
            card += p.amount;
          case PaymentMethod.bankTransfer:
            bankTransfer += p.amount;
          case PaymentMethod.credit:
            credit += p.amount;
        }
      }

      for (final item in s.items) {
        totalCost += item.costTotal;
        final existing = productAgg[item.productId];
        if (existing == null) {
          productAgg[item.productId] = _TopProductAgg(
            productId: item.productId,
            productName: item.productName,
            unitName: item.unitName,
            qtySold: item.qty,
            revenueAmount: item.lineTotal,
            costAmount: item.costTotal,
          );
        } else {
          existing.qtySold += item.qty;
          existing.revenueAmount += item.lineTotal;
          existing.costAmount += item.costTotal;
        }
      }
    }

    final topProducts =
        productAgg.values
            .map(
              (a) => TopSellingProduct(
                productId: a.productId,
                productName: a.productName,
                unitName: a.unitName,
                qtySold: a.qtySold,
                revenueAmount: a.revenueAmount,
                costAmount: a.costAmount,
              ),
            )
            .toList()
          ..sort((a, b) => b.revenueAmount.compareTo(a.revenueAmount));

    final movRows = await _db
        .customSelect(
          "SELECT amount, created_at FROM cash_drawer_movements WHERE type = 'CASH_OUT'",
        )
        .get();
    int cashOutExpenses = 0;
    for (final row in movRows) {
      final dt = DateTime.tryParse(row.read<String>('created_at'));
      if (dt != null && isInRange(dt)) {
        cashOutExpenses += _readMoney(row, 'amount');
      }
    }

    return DailySalesSummary(
      saleCount: saleCount,
      subtotalAmount: subtotal,
      discountAmount: discount,
      totalAmount: total,
      paidAmount: total - credit,
      creditAmount: credit,
      taxAmount: tax,
      cashAmount: cash,
      mobileWalletAmount: mobileWallet,
      cardAmount: card,
      bankTransferAmount: bankTransfer,
      totalCostAmount: totalCost,
      voidedCount: voidedCount,
      voidedAmount: voidedAmount,
      refundedCount: refundedCount,
      refundedAmount: refundedAmount,
      cashOutExpenses: cashOutExpenses,
      topSellingProducts: topProducts.take(8).toList(),
    );
  }

  Future<List<LowStockItem>> getLocalLowStockItems(String counterId) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM products WHERE archived_at IS NULL AND track_inventory = 1 AND stock_on_hand <= low_stock_threshold ORDER BY stock_on_hand ASC',
        )
        .get();
    return rows
        .map(
          (r) => LowStockItem(
            counterId: counterId,
            productId: r.read<String>('id'),
            sku: r.read<String>('sku'),
            name: r.read<String>('name'),
            qtyOnHand: r.read<double>('stock_on_hand'),
            lowStockThreshold: r.read<double>('low_stock_threshold'),
            baseUnitName: r.read<String>('base_unit_name'),
          ),
        )
        .toList();
  }

  Future<SaleReceipt> voidOrRefundLocalSale({
    required UserSession session,
    required String receiptId,
    required SaleStatus targetStatus,
    required String reason,
    required StaffMember approver,
  }) async {
    if (targetStatus != SaleStatus.voided &&
        targetStatus != SaleStatus.refunded) {
      throw const PosException('မမှန်ကန်သော ဘောင်ချာအခြေအနေ ဖြစ်နေပါသည်။');
    }
    if (!approver.role.isManagerOrOwner) {
      throw const PosException(
        'ဘောင်ချာဖျက်ခြင်း/ငွေပြန်အမ်းခြင်းကို Manager သို့မဟုတ် Owner ခွင့်ပြုချက်ဖြင့်သာ လုပ်ဆောင်နိုင်ပါသည်။',
      );
    }
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw const PosException('အကြောင်းအရင်း ထည့်သွင်းပါ။');
    }

    return _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM sales WHERE id = ? LIMIT 1',
            variables: [Variable.withString(receiptId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('ဘောင်ချာ မတွေ့ပါ။');
      }

      final row = rows.first;
      final receipt = _rowToSaleReceipt(row);
      if (receipt.status != SaleStatus.completed) {
        throw PosException(
          'ဤဘောင်ချာသည် ${receipt.status.label} ဖြစ်ပြီးသား ဖြစ်ပါသည်။',
        );
      }

      final rawItems = (jsonDecode(
        row.read<String>('items_json'),
      ) as List<dynamic>).cast<Map<String, dynamic>>();
      final products = await getAllProducts();
      final productById = {for (final p in products) p.id: p};

      for (final item in rawItems) {
        final productId = item['productId'] as String?;
        if (productId == null) continue;
        final product = productById[productId];
        if (product == null || !product.trackInventory) continue;

        final qty = (item['qty'] as num?)?.toDouble() ?? 0;
        final unitId = item['productUnitId'] as String? ?? '';
        final unitName = item['unitName'] as String? ?? '';
        final unit = product.units.firstWhere(
          (u) => u.id == unitId || u.unitName == unitName,
          orElse: () => product.defaultUnit,
        );
        final restoreBaseQty = qty * unit.conversionToBase;
        if (restoreBaseQty <= 0) continue;

        final nextBalance = product.stockOnHand + restoreBaseQty;
        await _db.customStatement(
          'UPDATE products SET stock_on_hand = ? WHERE id = ?',
          [nextBalance, product.id],
        );
        await _db.customStatement(
          '''
          INSERT INTO stock_movements (
            id, product_id, product_name, sku, base_unit_name, movement_type,
            qty_change, balance_after, note, created_by, sync_status, created_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''',
          [
            'mov-${UuidGenerator.v7()}',
            product.id,
            product.name,
            product.sku,
            product.baseUnitName,
            targetStatus == SaleStatus.voided
                ? 'VOID_RESTORE'
                : 'REFUND_RETURN',
            restoreBaseQty,
            nextBalance,
            '${receipt.invoiceNumber}: $cleanReason',
            approver.fullName,
            SyncStatus.pending.apiValue,
            DateTime.now().toIso8601String(),
          ],
        );
      }

      final now = DateTime.now();
      await _db.customStatement(
        '''
        UPDATE sales
        SET status = ?, status_reason = ?, status_updated_at = ?, approved_by_name = ?
        WHERE id = ?
        ''',
        [
          targetStatus.apiValue,
          cleanReason,
          now.toIso8601String(),
          approver.fullName,
          receiptId,
        ],
      );

      final action = targetStatus == SaleStatus.voided
          ? AuditActionType.saleVoided
          : AuditActionType.saleRefunded;
      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: action,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          approvedByUserId: approver.userId,
          approvedByName: approver.fullName,
          approvedByRole: approver.role,
          targetId: receipt.invoiceNumber,
          amountMmk: receipt.totalAmount,
          reason: cleanReason,
          details: '${receipt.invoiceNumber} (${targetStatus.label})',
          createdAt: now,
        ),
      );

      final saleCustomerId = row.readNullable<String>('customer_id');
      final creditPortion = receipt.payments
          .where((p) => p.method == PaymentMethod.credit)
          .fold<int>(0, (sum, p) => sum + p.amount);
      if (creditPortion > 0 && saleCustomerId != null) {
        await _applyCustomerCreditInTx(
          customerId: saleCustomerId,
          delta: -creditPortion,
          type: CreditTransactionType.voidReversal,
          saleId: receipt.id,
          invoiceNumber: receipt.invoiceNumber,
          note: cleanReason,
          actorUserId: approver.userId,
          actorName: approver.fullName,
          createdAt: now,
        );
      }

      return receipt.copyWith(
        status: targetStatus,
        statusReason: cleanReason,
        statusUpdatedAt: now,
        approvedByName: approver.fullName,
      );
    });
  }

  Future<void> insertAuditLog(AuditLogEntry entry) async {
    await _db.transaction(() async {
      await _insertAuditLogRow(entry);
    });
  }

  Future<void> _insertAuditLogRow(AuditLogEntry entry) async {
    await _db.customStatement(
      '''
      INSERT INTO audit_logs (
        id, action, actor_user_id, actor_name, actor_role,
        approved_by_user_id, approved_by_name, approved_by_role,
        target_id, amount_mmk, reason, details, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        entry.id,
        entry.action.apiValue,
        entry.actorUserId,
        entry.actorName,
        entry.actorRole.apiValue,
        entry.approvedByUserId,
        entry.approvedByName,
        entry.approvedByRole?.apiValue,
        entry.targetId,
        entry.amountMmk,
        entry.reason,
        entry.details,
        entry.createdAt.toIso8601String(),
      ],
    );
  }

  Future<List<AuditLogEntry>> getAuditLogs({int limit = 100}) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM audit_logs ORDER BY created_at DESC LIMIT ?',
          variables: [Variable.withInt(limit)],
        )
        .get();

    return rows
        .map(
          (r) => AuditLogEntry(
            id: r.read<String>('id'),
            action: AuditActionType.fromApi(r.read<String>('action')),
            actorUserId: r.read<String>('actor_user_id'),
            actorName: r.read<String>('actor_name'),
            actorRole: UserRole.fromApi(r.read<String>('actor_role')),
            approvedByUserId: r.readNullable<String>('approved_by_user_id'),
            approvedByName: r.readNullable<String>('approved_by_name'),
            approvedByRole: () {
              final roleRaw = r.readNullable<String>('approved_by_role');
              return roleRaw != null ? UserRole.fromApi(roleRaw) : null;
            }(),
            targetId: r.readNullable<String>('target_id'),
            amountMmk: r.readNullable<int>('amount_mmk'),
            reason: r.readNullable<String>('reason'),
            details: r.read<String>('details'),
            createdAt: DateTime.parse(r.read<String>('created_at')),
          ),
        )
        .toList();
  }

  Future<void> upsertHeldBill(HeldBill bill) async {
    final itemsJson = jsonEncode(
      bill.items
          .map(
            (l) => {
              'productId': l.product.id,
              'unitId': l.unit.id,
              'qty': l.qty,
              'unitPrice': l.unitPrice,
              'discountMode': l.discountMode.apiValue,
              'discountValue': l.discountValue,
              'discountAmount': l.discountAmount,
            },
          )
          .toList(),
    );
    await _db.transaction(() async {
      await _db.customStatement(
        '''
        INSERT OR REPLACE INTO held_bills (
          id, label, price_tier, order_discount_mode, order_discount_value,
          order_discount, customer_id, customer_name, held_by_name, items_json,
          held_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          bill.id,
          bill.label,
          bill.priceTier.apiValue,
          bill.orderDiscountMode.apiValue,
          bill.orderDiscountValue,
          bill.orderDiscount,
          bill.selectedCustomer?.id,
          bill.customerName,
          bill.heldByName,
          itemsJson,
          bill.heldAt.toIso8601String(),
        ],
      );
    });
  }

  Future<void> deleteHeldBill(String heldBillId) async {
    await _db.transaction(() async {
      await _db.customStatement('DELETE FROM held_bills WHERE id = ?', [
        heldBillId,
      ]);
    });
  }

  Future<List<HeldBill>> getHeldBills({
    required List<Product> products,
    required List<Customer> customers,
  }) async {
    final rows = await _db
        .customSelect('SELECT * FROM held_bills ORDER BY held_at DESC')
        .get();
    final productById = {for (final p in products) p.id: p};
    final customerById = {for (final c in customers) c.id: c};

    final bills = <HeldBill>[];
    for (final r in rows) {
      final rawItems = (jsonDecode(
        r.read<String>('items_json'),
      ) as List<dynamic>).cast<Map<String, dynamic>>();
      final priceTier =
          r.read<String>('price_tier') == PriceTier.wholesale.apiValue
          ? PriceTier.wholesale
          : PriceTier.retail;

      final lines = <CartLine>[];
      for (final raw in rawItems) {
        final product = productById[raw['productId'] as String? ?? ''];
        if (product == null) continue;
        final unitId = raw['unitId'] as String? ?? '';
        final unit = product.units.firstWhere(
          (u) => u.id == unitId,
          orElse: () => product.defaultUnit,
        );
        final qty = (raw['qty'] as num?)?.toDouble() ?? 1;
        final unitPrice = _toMoneyInt(raw['unitPrice']);
        final discMode = DiscountMode.fromApi(
          raw['discountMode'] as String? ?? 'AMOUNT',
        );
        final discVal = _toMoneyInt(raw['discountValue']);
        final tempGross = CartLine(
          product: product,
          unit: unit,
          qty: qty,
          unitPrice: unitPrice > 0 ? unitPrice : unit.priceFor(priceTier),
        ).grossTotal;
        final discAmt = DiscountMath.computeDiscountAmount(
          baseAmount: tempGross,
          mode: discMode,
          value: discVal > 0 ? discVal : _toMoneyInt(raw['discountAmount']),
        );
        lines.add(
          CartLine(
            product: product,
            unit: unit,
            qty: qty,
            unitPrice: unitPrice > 0 ? unitPrice : unit.priceFor(priceTier),
            discountMode: discMode,
            discountValue: discVal > 0 ? discVal : discAmt,
            discountAmount: discAmt,
          ),
        );
      }

      if (lines.isEmpty) continue;
      final customerId = r.readNullable<String>('customer_id');
      bills.add(
        HeldBill(
          id: r.read<String>('id'),
          label: r.read<String>('label'),
          items: lines,
          priceTier: priceTier,
          orderDiscountMode: DiscountMode.fromApi(
            r.read<String>('order_discount_mode'),
          ),
          orderDiscountValue: r.read<int>('order_discount_value'),
          orderDiscount: r.read<int>('order_discount'),
          selectedCustomer: customerId != null
              ? customerById[customerId]
              : null,
          customerName: r.read<String>('customer_name'),
          heldByName: r.read<String>('held_by_name'),
          heldAt: DateTime.parse(r.read<String>('held_at')),
        ),
      );
    }
    return bills;
  }

  // ---------------------------------------------------------------------------
  // Shift Open / Close (X-Report & Z-Report) and Cash In / Cash Out
  // ---------------------------------------------------------------------------

  ShiftRecord _rowToShift(QueryRow r) {
    final closedAtRaw = r.readNullable<String>('closed_at');
    return ShiftRecord(
      id: r.read<String>('id'),
      counterId: r.read<String>('counter_id'),
      counterName: r.read<String>('counter_name'),
      shopName: r.read<String>('shop_name'),
      status: ShiftStatus.fromApi(r.read<String>('status')),
      openingCash: _readMoney(r, 'opening_cash'),
      openedByUserId: r.read<String>('opened_by_user_id'),
      openedByName: r.read<String>('opened_by_name'),
      openedAt: DateTime.parse(r.read<String>('opened_at')),
      openingNote: r.readNullable<String>('opening_note'),
      closedByUserId: r.readNullable<String>('closed_by_user_id'),
      closedByName: r.readNullable<String>('closed_by_name'),
      closedAt: closedAtRaw != null ? DateTime.tryParse(closedAtRaw) : null,
      actualCash: r.data['actual_cash'] == null
          ? null
          : _readMoney(r, 'actual_cash'),
      expectedCash: r.data['expected_cash'] == null
          ? null
          : _readMoney(r, 'expected_cash'),
      varianceAmount: r.data['variance_amount'] == null
          ? null
          : _readMoney(r, 'variance_amount'),
      closingNote: r.readNullable<String>('closing_note'),
    );
  }

  CashDrawerMovement _rowToCashMovement(QueryRow r) {
    return CashDrawerMovement(
      id: r.read<String>('id'),
      shiftId: r.read<String>('shift_id'),
      type: CashMovementType.fromApi(r.read<String>('type')),
      amount: _readMoney(r, 'amount'),
      reason: r.read<String>('reason'),
      note: r.readNullable<String>('note'),
      actorUserId: r.read<String>('actor_user_id'),
      actorName: r.read<String>('actor_name'),
      actorRole: UserRole.fromApi(r.read<String>('actor_role')),
      createdAt: DateTime.parse(r.read<String>('created_at')),
    );
  }

  Future<ShiftRecord?> getOpenShift(String counterId) async {
    final rows = await _db
        .customSelect(
          "SELECT * FROM shifts WHERE counter_id = ? AND status = 'OPEN' ORDER BY opened_at DESC LIMIT 1",
          variables: [Variable.withString(counterId)],
        )
        .get();
    if (rows.isEmpty) return null;
    return _rowToShift(rows.first);
  }

  Future<List<ShiftRecord>> getShiftHistory({
    required String counterId,
    int limit = 30,
  }) async {
    final rows = await _db
        .customSelect(
          "SELECT * FROM shifts WHERE counter_id = ? AND status = 'CLOSED' ORDER BY closed_at DESC LIMIT ?",
          variables: [Variable.withString(counterId), Variable.withInt(limit)],
        )
        .get();
    return rows.map(_rowToShift).toList();
  }

  Future<List<CashDrawerMovement>> getCashMovementsForShift(
    String shiftId,
  ) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM cash_drawer_movements WHERE shift_id = ? ORDER BY created_at DESC',
          variables: [Variable.withString(shiftId)],
        )
        .get();
    return rows.map(_rowToCashMovement).toList();
  }

  Future<ShiftRecord> openLocalShift({
    required UserSession session,
    required int openingCash,
    String? note,
  }) async {
    if (!session.role.canManageShiftAndCash) {
      throw const PosException('ဤအကောင့်တွင် ဆိုင်ဖွင့်/ပိတ်ခွင့် မရှိပါ။');
    }
    if (openingCash < 0) {
      throw const PosException('အရင်းငွေ (Opening Cash) သည် 0 ထက် မနည်းရပါ။');
    }

    return _db.transaction(() async {
      final existing = await _db
          .customSelect(
            "SELECT id FROM shifts WHERE counter_id = ? AND status = 'OPEN' LIMIT 1",
            variables: [Variable.withString(session.counter.id)],
          )
          .get();
      if (existing.isNotEmpty) {
        throw const PosException(
          'လက်ရှိ ဆိုင်းတစ်ခု ဖွင့်ထားပြီးသား ဖြစ်နေပါသည်။',
          code: 'SHIFT_ALREADY_OPEN',
        );
      }

      final now = DateTime.now();
      final shiftId = UuidGenerator.v7();
      final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

      await _db.customStatement(
        '''
        INSERT INTO shifts (
          id, counter_id, counter_name, shop_name, status, opening_cash,
          opened_by_user_id, opened_by_name, opened_at, opening_note
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          shiftId,
          session.counter.id,
          session.counter.name,
          session.shop.name,
          ShiftStatus.open.apiValue,
          openingCash,
          session.userId,
          session.fullName,
          now.toIso8601String(),
          cleanNote,
        ],
      );

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.shiftOpened,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: shiftId,
          amountMmk: openingCash,
          reason: cleanNote,
          details:
              '${session.counter.name} ဆိုင်ဖွင့် (Opening Cash: $openingCash ကျပ်)',
          createdAt: now,
        ),
      );

      return ShiftRecord(
        id: shiftId,
        counterId: session.counter.id,
        counterName: session.counter.name,
        shopName: session.shop.name,
        status: ShiftStatus.open,
        openingCash: openingCash,
        openedByUserId: session.userId,
        openedByName: session.fullName,
        openedAt: now,
        openingNote: cleanNote,
      );
    });
  }

  Future<CashDrawerMovement> recordCashDrawerMovement({
    required UserSession session,
    required String shiftId,
    required CashMovementType type,
    required int amount,
    required String reason,
    String? note,
  }) async {
    if (!session.role.canManageShiftAndCash) {
      throw const PosException(
        'ဤအကောင့်တွင် ငွေသားအံဆွဲ မှတ်တမ်းတင်ခွင့် မရှိပါ။',
      );
    }
    if (amount <= 0) {
      throw const PosException('ငွေပမာဏသည် 0 ထက် ကြီးရပါမည်။');
    }
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw const PosException('အကြောင်းအရင်း ထည့်သွင်းပါ။');
    }

    return _db.transaction(() async {
      final shiftRows = await _db
          .customSelect(
            'SELECT * FROM shifts WHERE id = ? LIMIT 1',
            variables: [Variable.withString(shiftId)],
          )
          .get();
      if (shiftRows.isEmpty) {
        throw const PosException('ဆိုင်းမှတ်တမ်း မတွေ့ပါ။');
      }
      final shift = _rowToShift(shiftRows.first);
      if (shift.isClosed) {
        throw const PosException(
          'ပိတ်ပြီးသား ဆိုင်းထဲသို့ မှတ်တမ်းထည့်၍ မရပါ။',
        );
      }

      final now = DateTime.now();
      final movementId = UuidGenerator.v7();
      final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

      await _db.customStatement(
        '''
        INSERT INTO cash_drawer_movements (
          id, shift_id, type, amount, reason, note,
          actor_user_id, actor_name, actor_role, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          movementId,
          shiftId,
          type.apiValue,
          amount,
          cleanReason,
          cleanNote,
          session.userId,
          session.fullName,
          session.role.apiValue,
          now.toIso8601String(),
        ],
      );

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: type == CashMovementType.cashIn
              ? AuditActionType.cashIn
              : AuditActionType.cashOut,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: shiftId,
          amountMmk: amount,
          reason: cleanReason,
          details:
              '${type == CashMovementType.cashIn ? 'Cash In' : 'Cash Out'}: $cleanReason ($amount ကျပ်)',
          createdAt: now,
        ),
      );

      return CashDrawerMovement(
        id: movementId,
        shiftId: shiftId,
        type: type,
        amount: amount,
        reason: cleanReason,
        note: cleanNote,
        actorUserId: session.userId,
        actorName: session.fullName,
        actorRole: session.role,
        createdAt: now,
      );
    });
  }

  Future<ShiftReportSummary> buildShiftReport(ShiftRecord shift) async {
    return _db.transaction(() async {
      return _buildShiftReportInTx(shift);
    });
  }

  Future<ShiftReportSummary> _buildShiftReportInTx(ShiftRecord shift) async {
    final movements = await getCashMovementsForShift(shift.id);

    if (shift.isClosed) {
      final rows = await _db
          .customSelect(
            'SELECT z_report_json FROM shifts WHERE id = ? LIMIT 1',
            variables: [Variable.withString(shift.id)],
          )
          .get();
      final rawJson = rows.isNotEmpty
          ? rows.first.readNullable<String>('z_report_json')
          : null;
      if (rawJson != null && rawJson.isNotEmpty) {
        final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
        return ShiftReportSummary(
          shift: shift,
          generatedAt:
              DateTime.tryParse(decoded['generatedAt'] as String? ?? '') ??
              (shift.closedAt ?? DateTime.now()),
          saleCount: _toMoneyInt(decoded['saleCount']),
          subtotalAmount: _toMoneyInt(decoded['subtotalAmount']),
          discountAmount: _toMoneyInt(decoded['discountAmount']),
          taxAmount: _toMoneyInt(decoded['taxAmount']),
          netSalesAmount: _toMoneyInt(decoded['netSalesAmount']),
          voidedCount: _toMoneyInt(decoded['voidedCount']),
          voidedAmount: _toMoneyInt(decoded['voidedAmount']),
          refundedCount: _toMoneyInt(decoded['refundedCount']),
          refundedAmount: _toMoneyInt(decoded['refundedAmount']),
          cashSalesNet: _toMoneyInt(decoded['cashSalesNet']),
          mobileWalletSales: _toMoneyInt(decoded['mobileWalletSales']),
          cardSales: _toMoneyInt(decoded['cardSales']),
          bankTransferSales: _toMoneyInt(decoded['bankTransferSales']),
          creditSales: _toMoneyInt(decoded['creditSales']),
          priorShiftCashRefunds: _toMoneyInt(decoded['priorShiftCashRefunds']),
          cashInTotal: _toMoneyInt(decoded['cashInTotal']),
          cashOutTotal: _toMoneyInt(decoded['cashOutTotal']),
          cashMovements: movements,
        );
      }
    }

    final now = DateTime.now();
    final endTime = shift.closedAt ?? now;
    final openIso = shift.openedAt.toIso8601String();
    final endIso = endTime.toIso8601String();

    final saleRows = await _db
        .customSelect(
          '''
      SELECT * FROM sales
      WHERE branch_id = ?
        AND (
          shift_id = ?
          OR (shift_id IS NULL AND created_at >= ? AND created_at <= ?)
        )
      ORDER BY created_at DESC
      ''',
          variables: [
            Variable.withString(shift.counterId),
            Variable.withString(shift.id),
            Variable.withString(openIso),
            Variable.withString(endIso),
          ],
        )
        .get();

    final shiftSales = saleRows.map(_rowToSaleReceipt).toList();

    int saleCount = 0;
    int subtotalAmount = 0;
    int discountAmount = 0;
    int taxAmount = 0;
    int netSalesAmount = 0;
    int voidedCount = 0;
    int voidedAmount = 0;
    int refundedCount = 0;
    int refundedAmount = 0;
    int cashSalesNet = 0;
    int mobileWalletSales = 0;
    int cardSales = 0;
    int bankTransferSales = 0;
    int creditSales = 0;

    for (final s in shiftSales) {
      if (s.status == SaleStatus.voided) {
        voidedCount++;
        voidedAmount += s.totalAmount;
        continue;
      }
      if (s.status == SaleStatus.refunded) {
        refundedCount++;
        refundedAmount += s.totalAmount;
        continue;
      }

      saleCount++;
      subtotalAmount += s.subtotal;
      discountAmount += s.orderDiscount + s.itemDiscountsTotal;
      taxAmount += s.taxAmount;
      netSalesAmount += s.totalAmount;

      for (final p in s.payments) {
        switch (p.method) {
          case PaymentMethod.cash:
            cashSalesNet += p.amount;
          case PaymentMethod.mobileWallet:
            mobileWalletSales += p.amount;
          case PaymentMethod.card:
            cardSales += p.amount;
          case PaymentMethod.bankTransfer:
            bankTransferSales += p.amount;
          case PaymentMethod.credit:
            creditSales += p.amount;
        }
      }
    }

    // Account for sales from prior shifts that were voided/refunded during this shift.
    final priorVoidRefundRows = await _db
        .customSelect(
          '''
      SELECT * FROM sales
      WHERE branch_id = ?
        AND (shift_id IS NULL OR shift_id != ?)
        AND status IN ('VOIDED', 'REFUNDED')
        AND status_updated_at IS NOT NULL
        AND status_updated_at >= ?
        AND status_updated_at <= ?
        AND created_at < ?
      ''',
          variables: [
            Variable.withString(shift.counterId),
            Variable.withString(shift.id),
            Variable.withString(openIso),
            Variable.withString(endIso),
            Variable.withString(openIso),
          ],
        )
        .get();

    int priorShiftCashRefunds = 0;
    for (final row in priorVoidRefundRows) {
      final receipt = _rowToSaleReceipt(row);
      if (receipt.status == SaleStatus.voided) {
        voidedCount++;
        voidedAmount += receipt.totalAmount;
      } else {
        refundedCount++;
        refundedAmount += receipt.totalAmount;
      }
      for (final p in receipt.payments) {
        if (p.method == PaymentMethod.cash) {
          priorShiftCashRefunds += p.amount;
        }
      }
    }

    int cashInTotal = 0;
    int cashOutTotal = 0;
    for (final m in movements) {
      if (m.type == CashMovementType.cashIn) {
        cashInTotal += m.amount;
      } else {
        cashOutTotal += m.amount;
      }
    }

    return ShiftReportSummary(
      shift: shift,
      generatedAt: now,
      saleCount: saleCount,
      subtotalAmount: subtotalAmount,
      discountAmount: discountAmount,
      taxAmount: taxAmount,
      netSalesAmount: netSalesAmount,
      voidedCount: voidedCount,
      voidedAmount: voidedAmount,
      refundedCount: refundedCount,
      refundedAmount: refundedAmount,
      cashSalesNet: cashSalesNet,
      mobileWalletSales: mobileWalletSales,
      cardSales: cardSales,
      bankTransferSales: bankTransferSales,
      creditSales: creditSales,
      priorShiftCashRefunds: priorShiftCashRefunds,
      cashInTotal: cashInTotal,
      cashOutTotal: cashOutTotal,
      cashMovements: movements,
    );
  }

  Future<ShiftReportSummary> closeLocalShift({
    required UserSession session,
    required String shiftId,
    required int actualCash,
    String? note,
  }) async {
    if (!session.role.canManageShiftAndCash) {
      throw const PosException('ဤအကောင့်တွင် ဆိုင်ပိတ်ခွင့် မရှိပါ။');
    }
    if (actualCash < 0) {
      throw const PosException('တကယ့်ငွေသားပမာဏသည် 0 ထက် မနည်းရပါ။');
    }

    return _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM shifts WHERE id = ? LIMIT 1',
            variables: [Variable.withString(shiftId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('ဆိုင်းမှတ်တမ်း မတွေ့ပါ။');
      }
      final openShift = _rowToShift(rows.first);
      if (openShift.isClosed) {
        throw const PosException('ဤဆိုင်းကို ပိတ်ပြီးသား ဖြစ်ပါသည်။');
      }

      final closedAt = DateTime.now();
      final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

      final liveReport = await _buildShiftReportInTx(openShift);
      final expectedCash = liveReport.expectedCash;
      final variance = actualCash - expectedCash;

      final closedShift = ShiftRecord(
        id: openShift.id,
        counterId: openShift.counterId,
        counterName: openShift.counterName,
        shopName: openShift.shopName,
        status: ShiftStatus.closed,
        openingCash: openShift.openingCash,
        openedByUserId: openShift.openedByUserId,
        openedByName: openShift.openedByName,
        openedAt: openShift.openedAt,
        openingNote: openShift.openingNote,
        closedByUserId: session.userId,
        closedByName: session.fullName,
        closedAt: closedAt,
        actualCash: actualCash,
        expectedCash: expectedCash,
        varianceAmount: variance,
        closingNote: cleanNote,
      );

      final zReportJson = jsonEncode({
        'generatedAt': closedAt.toIso8601String(),
        'saleCount': liveReport.saleCount,
        'subtotalAmount': liveReport.subtotalAmount,
        'discountAmount': liveReport.discountAmount,
        'taxAmount': liveReport.taxAmount,
        'netSalesAmount': liveReport.netSalesAmount,
        'voidedCount': liveReport.voidedCount,
        'voidedAmount': liveReport.voidedAmount,
        'refundedCount': liveReport.refundedCount,
        'refundedAmount': liveReport.refundedAmount,
        'cashSalesNet': liveReport.cashSalesNet,
        'mobileWalletSales': liveReport.mobileWalletSales,
        'cardSales': liveReport.cardSales,
        'bankTransferSales': liveReport.bankTransferSales,
        'creditSales': liveReport.creditSales,
        'priorShiftCashRefunds': liveReport.priorShiftCashRefunds,
        'cashInTotal': liveReport.cashInTotal,
        'cashOutTotal': liveReport.cashOutTotal,
      });

      await _db.customStatement(
        '''
        UPDATE shifts
        SET status = ?,
            closed_by_user_id = ?,
            closed_by_name = ?,
            closed_at = ?,
            actual_cash = ?,
            expected_cash = ?,
            variance_amount = ?,
            closing_note = ?,
            z_report_json = ?
        WHERE id = ?
        ''',
        [
          ShiftStatus.closed.apiValue,
          session.userId,
          session.fullName,
          closedAt.toIso8601String(),
          actualCash,
          expectedCash,
          variance,
          cleanNote,
          zReportJson,
          shiftId,
        ],
      );

      final varianceLabel = variance == 0
          ? 'ကိုက်ညီသည် (0 ကျပ်)'
          : variance > 0
          ? 'ပိုငွေ Over (+$variance ကျပ်)'
          : 'လိုငွေ Short ($variance ကျပ်)';

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.shiftClosed,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: shiftId,
          amountMmk: actualCash,
          reason: cleanNote,
          details:
              '${openShift.counterName} ဆိုင်းပိတ် (Expected: $expectedCash, Actual: $actualCash, $varianceLabel)',
          createdAt: closedAt,
        ),
      );

      return ShiftReportSummary(
        shift: closedShift,
        generatedAt: closedAt,
        saleCount: liveReport.saleCount,
        subtotalAmount: liveReport.subtotalAmount,
        discountAmount: liveReport.discountAmount,
        taxAmount: liveReport.taxAmount,
        netSalesAmount: liveReport.netSalesAmount,
        voidedCount: liveReport.voidedCount,
        voidedAmount: liveReport.voidedAmount,
        refundedCount: liveReport.refundedCount,
        refundedAmount: liveReport.refundedAmount,
        cashSalesNet: liveReport.cashSalesNet,
        mobileWalletSales: liveReport.mobileWalletSales,
        cardSales: liveReport.cardSales,
        bankTransferSales: liveReport.bankTransferSales,
        creditSales: liveReport.creditSales,
        priorShiftCashRefunds: liveReport.priorShiftCashRefunds,
        cashInTotal: liveReport.cashInTotal,
        cashOutTotal: liveReport.cashOutTotal,
        cashMovements: liveReport.cashMovements,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Credit / Debt Tracking & Repayments
  // ---------------------------------------------------------------------------

  Future<void> _applyCustomerCreditInTx({
    required String customerId,
    required int delta,
    required CreditTransactionType type,
    required String actorUserId,
    required String actorName,
    required DateTime createdAt,
    PaymentMethod? paymentMethod,
    String? referenceNo,
    String? saleId,
    String? invoiceNumber,
    String? note,
  }) async {
    final custRows = await _db
        .customSelect(
          'SELECT * FROM customers WHERE id = ? LIMIT 1',
          variables: [Variable.withString(customerId)],
        )
        .get();
    if (custRows.isEmpty) {
      throw const PosException('ဝယ်သူ (Customer) မတွေ့ပါ။');
    }
    final r = custRows.first;
    final customerName = r.read<String>('name');
    final currentBalance = _readMoney(r, 'credit_balance');
    final creditLimit = _readMoney(r, 'credit_limit');
    final nextBalance = (currentBalance + delta).clamp(0, 1 << 60);

    if (delta > 0 && creditLimit > 0 && nextBalance > creditLimit) {
      throw const PosException(
        'ဝယ်သူ၏ အကြွေးကန့်သတ်ချက် ကျော်လွန်နေပါသည်။',
        code: 'CREDIT_LIMIT_EXCEEDED',
      );
    }

    await _db.customStatement(
      'UPDATE customers SET credit_balance = ? WHERE id = ?',
      [nextBalance, customerId],
    );

    await _db.customStatement(
      '''
      INSERT INTO credit_ledger (
        id, customer_id, customer_name, type, amount, balance_after,
        payment_method, reference_no, sale_id, invoice_number, note,
        actor_user_id, actor_name, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        UuidGenerator.v7(),
        customerId,
        customerName,
        type.apiValue,
        delta.abs(),
        nextBalance,
        paymentMethod?.apiValue,
        referenceNo,
        saleId,
        invoiceNumber,
        note,
        actorUserId,
        actorName,
        createdAt.toIso8601String(),
      ],
    );
  }

  Future<Customer> createLocalCustomer({
    required String name,
    String? phone,
    required int creditLimit,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const PosException('ဖောက်သည်အမည် ထည့်သွင်းပါ။');
    }
    if (creditLimit < 0) {
      throw const PosException('အကြွေးကန့်သတ်ချက် 0 ထက် မနည်းရပါ။');
    }
    final cleanPhone = phone?.trim().isNotEmpty == true ? phone!.trim() : null;
    final phoneError = PhoneValidator.validateOptional(cleanPhone);
    if (phoneError != null) {
      throw PosException(phoneError, code: 'INVALID_PHONE');
    }
    final customer = Customer(
      id: 'cust-${UuidGenerator.v7()}',
      name: cleanName,
      phone: cleanPhone,
      creditBalance: 0,
      creditLimit: creditLimit,
    );
    await upsertCustomer(customer);
    return customer;
  }

  Future<void> deleteLocalCustomer({
    required UserSession session,
    required String customerId,
  }) async {
    if (!session.role.canDeleteCustomer) {
      throw const PosException(
        'ဖောက်သည် ဖျက်ပိုင်ခွင့် ဆိုင်ပိုင်ရှင် (Owner) တွင်သာ ရှိပါသည်။',
        code: 'FORBIDDEN',
      );
    }
    final cleanId = customerId.trim();
    if (cleanId.isEmpty) {
      throw const PosException('ဖောက်သည် မတွေ့ပါ။');
    }
    if (cleanId == 'cust-walkin') {
      throw const PosException(
        'Walk-in Customer ကို ဖျက်၍ မရပါ။',
        code: 'WALKIN_PROTECTED',
      );
    }

    await _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM customers WHERE id = ? LIMIT 1',
            variables: [Variable.withString(cleanId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('ဖောက်သည် မတွေ့ပါ။');
      }
      final row = rows.first;
      final name = row.read<String>('name');
      final phone = row.readNullable<String>('phone');
      final balance = _readMoney(row, 'credit_balance');
      if (balance > 0) {
        throw const PosException(
          'အကြွေးကျန်ရှိနေသော ဖောက်သည်ကို ဖျက်၍ မရပါ။ အကြွေးအရင် ရှင်းလင်းပေးပါ။',
          code: 'CUSTOMER_HAS_DEBT',
        );
      }

      await _db.customStatement(
        'DELETE FROM customers WHERE id = ?',
        [cleanId],
      );

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.customerDeleted,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: cleanId,
          details:
              'ဖောက်သည် "$name"${phone != null ? ' ($phone)' : ''} ကို ဖျက်လိုက်သည်',
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  Future<CreditLedgerEntry> recordCreditRepayment({
    required UserSession session,
    required String customerId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
  }) async {
    if (amount <= 0) {
      throw const PosException('ပြန်ဆပ်ငွေပမာဏသည် 0 ထက် ကြီးရပါမည်။');
    }
    if (paymentMethod == PaymentMethod.credit) {
      throw const PosException('အကြွေးဆပ်ရန် ငွေပေးချေမှုနည်းလမ်း ရွေးချယ်ပါ။');
    }

    return _db.transaction(() async {
      final custRows = await _db
          .customSelect(
            'SELECT * FROM customers WHERE id = ? LIMIT 1',
            variables: [Variable.withString(customerId)],
          )
          .get();
      if (custRows.isEmpty) {
        throw const PosException('ဖောက်သည် မတွေ့ပါ။');
      }
      final cRow = custRows.first;
      final customerName = cRow.read<String>('name');
      final currentBalance = _readMoney(cRow, 'credit_balance');
      if (currentBalance <= 0) {
        throw const PosException('ဤဖောက်သည်တွင် အကြွေးကျန် မရှိပါ။');
      }
      if (amount > currentBalance) {
        throw PosException(
          'ပြန်ဆပ်ငွေသည် လက်ရှိအကြွေးကျန် ($currentBalance ကျပ်) ထက် မကျော်ရပါ။',
        );
      }

      final now = DateTime.now();
      final nextBalance = currentBalance - amount;
      final cleanRef = referenceNo?.trim().isNotEmpty == true
          ? referenceNo!.trim()
          : null;
      final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

      await _db.customStatement(
        'UPDATE customers SET credit_balance = ? WHERE id = ?',
        [nextBalance, customerId],
      );

      final entryId = UuidGenerator.v7();
      await _db.customStatement(
        '''
        INSERT INTO credit_ledger (
          id, customer_id, customer_name, type, amount, balance_after,
          payment_method, reference_no, sale_id, invoice_number, note,
          actor_user_id, actor_name, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          entryId,
          customerId,
          customerName,
          CreditTransactionType.repayment.apiValue,
          amount,
          nextBalance,
          paymentMethod.apiValue,
          cleanRef,
          null,
          null,
          cleanNote,
          session.userId,
          session.fullName,
          now.toIso8601String(),
        ],
      );

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.creditRepayment,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: customerId,
          amountMmk: amount,
          reason: cleanNote ?? cleanRef,
          details:
              '$customerName အကြွေးပြန်ဆပ် ($amount ကျပ် • ${paymentMethod.label} → ကျန် $nextBalance ကျပ်)',
          createdAt: now,
        ),
      );

      // If paid in CASH during an open shift, record a Cash In drawer movement so drawer reconciles.
      if (paymentMethod == PaymentMethod.cash) {
        final openShiftRows = await _db
            .customSelect(
              "SELECT id FROM shifts WHERE counter_id = ? AND status = 'OPEN' LIMIT 1",
              variables: [Variable.withString(session.counter.id)],
            )
            .get();
        if (openShiftRows.isNotEmpty) {
          final openShiftId = openShiftRows.first.read<String>('id');
          await _db.customStatement(
            '''
            INSERT INTO cash_drawer_movements (
              id, shift_id, type, amount, reason, note,
              actor_user_id, actor_name, actor_role, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''',
            [
              UuidGenerator.v7(),
              openShiftId,
              CashMovementType.cashIn.apiValue,
              amount,
              'အကြွေးပြန်ဆပ် ($customerName)',
              cleanNote ?? cleanRef,
              session.userId,
              session.fullName,
              session.role.apiValue,
              now.toIso8601String(),
            ],
          );
        }
      }

      return CreditLedgerEntry(
        id: entryId,
        customerId: customerId,
        customerName: customerName,
        type: CreditTransactionType.repayment,
        amount: amount,
        balanceAfter: nextBalance,
        paymentMethod: paymentMethod,
        referenceNo: cleanRef,
        note: cleanNote,
        actorUserId: session.userId,
        actorName: session.fullName,
        createdAt: now,
      );
    });
  }

  Future<List<CreditLedgerEntry>> getCreditLedger({
    String? customerId,
    int limit = 100,
  }) async {
    final rows = customerId != null
        ? await _db
              .customSelect(
                'SELECT * FROM credit_ledger WHERE customer_id = ? ORDER BY created_at DESC LIMIT ?',
                variables: [
                  Variable.withString(customerId),
                  Variable.withInt(limit),
                ],
              )
              .get()
        : await _db
              .customSelect(
                'SELECT * FROM credit_ledger ORDER BY created_at DESC LIMIT ?',
                variables: [Variable.withInt(limit)],
              )
              .get();

    return rows
        .map(
          (r) => CreditLedgerEntry(
            id: r.read<String>('id'),
            customerId: r.read<String>('customer_id'),
            customerName: r.read<String>('customer_name'),
            type: CreditTransactionType.fromApi(r.read<String>('type')),
            amount: _readMoney(r, 'amount'),
            balanceAfter: _readMoney(r, 'balance_after'),
            paymentMethod: () {
              final raw = r.readNullable<String>('payment_method');
              return raw != null ? PaymentMethod.fromApi(raw) : null;
            }(),
            referenceNo: r.readNullable<String>('reference_no'),
            saleId: r.readNullable<String>('sale_id'),
            invoiceNumber: r.readNullable<String>('invoice_number'),
            note: r.readNullable<String>('note'),
            actorUserId: r.read<String>('actor_user_id'),
            actorName: r.read<String>('actor_name'),
            createdAt: DateTime.parse(r.read<String>('created_at')),
          ),
        )
        .toList();
  }

  Future<void> updateProductCostPrice(String productId, int costPrice) async {
    if (costPrice < 0) {
      throw const PosException('အရင်းဈေးသည် 0 ထက် မနည်းရပါ။');
    }
    await _db.transaction(() async {
      await _db.customStatement(
        'UPDATE products SET cost_price = ? WHERE id = ?',
        [costPrice, productId],
      );
    });
  }

  Future<Product> addBarcodeToLocalProduct({
    required String productId,
    required String barcode,
  }) async {
    final clean = barcode.trim();
    if (clean.isEmpty) {
      throw const PosException('Barcode ထည့်သွင်းပါ။');
    }
    return _db.transaction(() async {
      final all = await getProducts();
      final target = all.cast<Product?>().firstWhere(
        (p) => p?.id == productId,
        orElse: () => null,
      );
      if (target == null) {
        throw const PosException('ပစ္စည်း မတွေ့ပါ။');
      }
      final lower = clean.toLowerCase();
      for (final p in all) {
        final has = p.barcodes.any((b) => b.trim().toLowerCase() == lower);
        if (has && p.id != productId) {
          throw PosException(
            'Barcode "$clean" ကို "${p.name}" တွင် အသုံးပြုပြီးသား ဖြစ်နေပါသည်။',
            code: 'DUPLICATE_BARCODE',
          );
        }
      }
      if (target.barcodes.any((b) => b.trim().toLowerCase() == lower)) {
        return target;
      }
      final updatedBarcodes = [...target.barcodes, clean];
      await _db.customStatement(
        'UPDATE products SET barcodes_json = ? WHERE id = ?',
        [jsonEncode(updatedBarcodes), productId],
      );
      return Product(
        id: target.id,
        sku: target.sku,
        name: target.name,
        categoryId: target.categoryId,
        baseUnitName: target.baseUnitName,
        barcodes: updatedBarcodes,
        stockOnHand: target.stockOnHand,
        costPrice: target.costPrice,
        lowStockThreshold: target.lowStockThreshold,
        units: target.units,
        visualKey: target.visualKey,
        trackInventory: target.trackInventory,
        variant: target.variant,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Purchase Orders (PO), Suppliers, Accounts Payable (AP) & Weighted Average COGS
  // ---------------------------------------------------------------------------

  static const _wacCalculator = CalculateWeightedAverageCostUseCase();

  Supplier _rowToSupplier(QueryRow r) {
    return Supplier(
      id: r.read<String>('id'),
      name: r.read<String>('name'),
      phone: r.readNullable<String>('phone'),
      address: r.readNullable<String>('address'),
      note: r.readNullable<String>('note'),
      payableBalance: _readMoney(r, 'payable_balance'),
      createdAt: DateTime.parse(r.read<String>('created_at')),
    );
  }

  PurchaseOrder _rowToPurchaseOrder(QueryRow r) {
    final rawItems = (jsonDecode(r.read<String>('items_json')) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final items = rawItems
        .map(
          (m) => PurchaseOrderItem(
            id: m['id'] as String,
            productId: m['productId'] as String,
            productName: m['productName'] as String,
            sku: m['sku'] as String,
            unitId: m['unitId'] as String,
            unitName: m['unitName'] as String,
            conversionToBase: (m['conversionToBase'] as num).toDouble(),
            orderedQty: (m['orderedQty'] as num).toDouble(),
            receivedQty: (m['receivedQty'] as num?)?.toDouble() ?? 0,
            unitCost: _toMoneyInt(m['unitCost']),
          ),
        )
        .toList();
    final receivedAtRaw = r.readNullable<String>('received_at');
    return PurchaseOrder(
      id: r.read<String>('id'),
      poNumber: r.read<String>('po_number'),
      supplierId: r.read<String>('supplier_id'),
      supplierName: r.read<String>('supplier_name'),
      status: PurchaseOrderStatus.fromApi(r.read<String>('status')),
      items: items,
      orderedTotalAmount: _readMoney(r, 'ordered_total_amount'),
      receivedAmount: _readMoney(r, 'received_amount'),
      paidAmount: _readMoney(r, 'paid_amount'),
      note: r.readNullable<String>('note'),
      createdBy: r.read<String>('created_by'),
      createdAt: DateTime.parse(r.read<String>('created_at')),
      receivedAt: receivedAtRaw != null ? DateTime.parse(receivedAtRaw) : null,
    );
  }

  String _encodePoItems(List<PurchaseOrderItem> items) {
    return jsonEncode(
      items
          .map(
            (i) => {
              'id': i.id,
              'productId': i.productId,
              'productName': i.productName,
              'sku': i.sku,
              'unitId': i.unitId,
              'unitName': i.unitName,
              'conversionToBase': i.conversionToBase,
              'orderedQty': i.orderedQty,
              'receivedQty': i.receivedQty,
              'unitCost': i.unitCost,
            },
          )
          .toList(),
    );
  }

  Future<List<Supplier>> getSuppliers() async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM suppliers ORDER BY payable_balance DESC, name ASC',
        )
        .get();
    return rows.map(_rowToSupplier).toList();
  }

  Future<Supplier> saveLocalSupplier({
    String? id,
    required UserSession session,
    required String name,
    String? phone,
    String? address,
    String? note,
  }) async {
    if (!session.role.canManageSuppliersAndPurchases) {
      throw const PosException('Supplier စီမံခန့်ခွဲခွင့် မရှိပါ။');
    }
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const PosException('Supplier အမည် ထည့်သွင်းပါ။');
    }
    final cleanPhone = phone?.trim().isNotEmpty == true ? phone!.trim() : null;
    final phoneError = PhoneValidator.validateOptional(cleanPhone);
    if (phoneError != null) {
      throw PosException(phoneError, code: 'INVALID_PHONE');
    }
    final cleanAddress = address?.trim().isNotEmpty == true
        ? address!.trim()
        : null;
    final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

    return _db.transaction(() async {
      if (id != null && id.trim().isNotEmpty) {
        final existing = await _db
            .customSelect(
              'SELECT * FROM suppliers WHERE id = ? LIMIT 1',
              variables: [Variable.withString(id)],
            )
            .get();
        if (existing.isEmpty) {
          throw const PosException('Supplier မတွေ့ပါ။');
        }
        final current = _rowToSupplier(existing.first);
        await _db.customStatement(
          '''
          UPDATE suppliers
          SET name = ?, phone = ?, address = ?, note = ?
          WHERE id = ?
          ''',
          [cleanName, cleanPhone, cleanAddress, cleanNote, id],
        );
        return current.copyWith(
          name: cleanName,
          phone: cleanPhone,
          address: cleanAddress,
          note: cleanNote,
        );
      }

      final now = DateTime.now();
      final supplier = Supplier(
        id: 'sup-${UuidGenerator.v7()}',
        name: cleanName,
        phone: cleanPhone,
        address: cleanAddress,
        note: cleanNote,
        payableBalance: 0,
        createdAt: now,
      );
      await _db.customStatement(
        '''
        INSERT INTO suppliers (
          id, name, phone, address, note, payable_balance, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          supplier.id,
          supplier.name,
          supplier.phone,
          supplier.address,
          supplier.note,
          0,
          now.toIso8601String(),
        ],
      );
      return supplier;
    });
  }

  Future<void> deleteLocalSupplier({
    required UserSession session,
    required String supplierId,
  }) async {
    if (!session.role.canDeleteSupplier) {
      throw const PosException(
        'Supplier ဖျက်ပိုင်ခွင့် ဆိုင်ပိုင်ရှင် (Owner) တွင်သာ ရှိပါသည်။',
        code: 'FORBIDDEN',
      );
    }
    final cleanId = supplierId.trim();
    if (cleanId.isEmpty) {
      throw const PosException('Supplier မတွေ့ပါ။');
    }

    await _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM suppliers WHERE id = ? LIMIT 1',
            variables: [Variable.withString(cleanId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('Supplier မတွေ့ပါ။');
      }
      final row = rows.first;
      final name = row.read<String>('name');
      final phone = row.readNullable<String>('phone');
      final payable = _readMoney(row, 'payable_balance');
      if (payable > 0) {
        throw const PosException(
          'ပေးရန်ကျန်ငွေ (AP) ရှိနေသော Supplier ကို ဖျက်၍ မရပါ။ ငွေအရင် ရှင်းလင်းပေးပါ။',
          code: 'SUPPLIER_HAS_PAYABLE',
        );
      }

      final openPos = await _db
          .customSelect(
            "SELECT id FROM purchase_orders WHERE supplier_id = ? AND status IN ('ORDERED', 'PARTIALLY_RECEIVED') LIMIT 1",
            variables: [Variable.withString(cleanId)],
          )
          .get();
      if (openPos.isNotEmpty) {
        throw const PosException(
          'မပြီးသေးသော အဝယ်အော်ဒါ (PO) ရှိနေသော Supplier ကို ဖျက်၍ မရပါ။',
          code: 'SUPPLIER_HAS_OPEN_PO',
        );
      }

      await _db.customStatement('DELETE FROM suppliers WHERE id = ?', [cleanId]);

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.supplierDeleted,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: cleanId,
          details:
              'Supplier "$name"${phone != null ? ' ($phone)' : ''} ကို ဖျက်လိုက်သည်',
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  Future<List<PurchaseOrder>> getPurchaseOrders({String? supplierId}) async {
    final rows = supplierId != null
        ? await _db
              .customSelect(
                'SELECT * FROM purchase_orders WHERE supplier_id = ? ORDER BY created_at DESC',
                variables: [Variable.withString(supplierId)],
              )
              .get()
        : await _db
              .customSelect(
                'SELECT * FROM purchase_orders ORDER BY created_at DESC',
              )
              .get();
    return rows.map(_rowToPurchaseOrder).toList();
  }

  Future<PurchaseOrder> createLocalPurchaseOrder({
    required UserSession session,
    required String supplierId,
    required List<CreatePurchaseOrderItemInput> items,
    String? note,
    bool receiveImmediately = false,
    int paidNow = 0,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? referenceNo,
  }) async {
    if (!session.role.canManageSuppliersAndPurchases) {
      throw const PosException('အဝယ်အော်ဒါ (PO) ဖွင့်ခွင့် မရှိပါ။');
    }
    if (items.isEmpty) {
      throw const PosException('အဝယ်ပစ္စည်း အနည်းဆုံး ၁ မျိုး ထည့်သွင်းပါ။');
    }

    return _db.transaction(() async {
      final supRows = await _db
          .customSelect(
            'SELECT * FROM suppliers WHERE id = ? LIMIT 1',
            variables: [Variable.withString(supplierId)],
          )
          .get();
      if (supRows.isEmpty) {
        throw const PosException('Supplier မတွေ့ပါ။');
      }
      final supplier = _rowToSupplier(supRows.first);

      final allProducts = await getProducts();
      final byProductId = {for (final p in allProducts) p.id: p};

      final poItems = <PurchaseOrderItem>[];
      var orderedTotal = 0;

      for (final input in items) {
        if (input.qty <= 0 || !input.qty.isFinite) {
          throw const PosException('အဝယ်အရေအတွက်သည် 0 ထက် ကြီးရပါမည်။');
        }
        if (input.unitCost < 0) {
          throw const PosException('အဝယ်အရင်းဈေးသည် 0 ထက် မနည်းရပါ။');
        }
        final product = byProductId[input.productId];
        if (product == null) {
          throw const PosException('ရွေးချယ်ထားသော ပစ္စည်း မတွေ့ပါ။');
        }
        final unit = product.units.firstWhere(
          (u) => u.id == input.unitId,
          orElse: () => product.defaultUnit,
        );
        final item = PurchaseOrderItem(
          id: 'poi-${UuidGenerator.v7()}',
          productId: product.id,
          productName: product.name,
          sku: product.sku,
          unitId: unit.id,
          unitName: unit.unitName,
          conversionToBase: unit.conversionToBase,
          orderedQty: input.qty,
          receivedQty: 0,
          unitCost: input.unitCost,
        );
        orderedTotal += item.lineTotal;
        poItems.add(item);
      }

      final now = DateTime.now();
      final countRow = await _db
          .customSelect('SELECT COUNT(*) AS cnt FROM purchase_orders')
          .get();
      final seq = countRow.first.read<int>('cnt') + 1001;
      final datePart =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final poNumber = 'PO-${session.counter.code}-$datePart-$seq';
      final poId = 'po-${UuidGenerator.v7()}';
      final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

      await _db.customStatement(
        '''
        INSERT INTO purchase_orders (
          id, po_number, supplier_id, supplier_name, status, items_json,
          ordered_total_amount, received_amount, paid_amount, note,
          created_by, created_at, received_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          poId,
          poNumber,
          supplier.id,
          supplier.name,
          PurchaseOrderStatus.ordered.apiValue,
          _encodePoItems(poItems),
          orderedTotal,
          0,
          0,
          cleanNote,
          session.fullName,
          now.toIso8601String(),
          null,
        ],
      );

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.purchaseOrderCreated,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: poNumber,
          amountMmk: orderedTotal,
          reason: cleanNote,
          details:
              '$poNumber (${supplier.name}) • ${poItems.length} မျိုး • $orderedTotal ကျပ်',
          createdAt: now,
        ),
      );

      final createdOrder = PurchaseOrder(
        id: poId,
        poNumber: poNumber,
        supplierId: supplier.id,
        supplierName: supplier.name,
        status: PurchaseOrderStatus.ordered,
        items: poItems,
        orderedTotalAmount: orderedTotal,
        receivedAmount: 0,
        paidAmount: 0,
        note: cleanNote,
        createdBy: session.fullName,
        createdAt: now,
      );

      if (!receiveImmediately) {
        return createdOrder;
      }

      final receiveResult = await _receivePurchaseOrderInTx(
        session: session,
        purchaseOrderId: poId,
        items: poItems
            .map(
              (item) => ReceivePurchaseItemInput(
                purchaseOrderItemId: item.id,
                receiveQty: item.orderedQty,
              ),
            )
            .toList(),
        paidNow: paidNow,
        paymentMethod: paymentMethod,
        referenceNo: referenceNo,
        note: cleanNote,
      );
      return receiveResult.order;
    });
  }

  Future<({PurchaseOrder order, List<CostUpdateSummary> costUpdates})>
  receiveLocalPurchaseOrder({
    required UserSession session,
    required String purchaseOrderId,
    required List<ReceivePurchaseItemInput> items,
    required int paidNow,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
  }) async {
    if (!session.role.canManageSuppliersAndPurchases) {
      throw const PosException('PO ကုန်အဝင်လက်ခံခွင့် မရှိပါ။');
    }
    return _db.transaction(() async {
      return _receivePurchaseOrderInTx(
        session: session,
        purchaseOrderId: purchaseOrderId,
        items: items,
        paidNow: paidNow,
        paymentMethod: paymentMethod,
        referenceNo: referenceNo,
        note: note,
      );
    });
  }

  Future<({PurchaseOrder order, List<CostUpdateSummary> costUpdates})>
  _receivePurchaseOrderInTx({
    required UserSession session,
    required String purchaseOrderId,
    required List<ReceivePurchaseItemInput> items,
    required int paidNow,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
  }) async {
    if (paidNow < 0) {
      throw const PosException('ပေးချေငွေသည် 0 ထက် မနည်းရပါ။');
    }
    if (paidNow > 0 && paymentMethod == PaymentMethod.credit) {
      throw const PosException(
        'ပေးချေငွေနည်းလမ်း (ငွေသား/ဘဏ်/ပိုက်ဆံအိတ်) ရွေးချယ်ပါ။',
      );
    }

    final poRows = await _db
        .customSelect(
          'SELECT * FROM purchase_orders WHERE id = ? LIMIT 1',
          variables: [Variable.withString(purchaseOrderId)],
        )
        .get();
    if (poRows.isEmpty) {
      throw const PosException('အဝယ်အော်ဒါ (PO) မတွေ့ပါ။');
    }
    final po = _rowToPurchaseOrder(poRows.first);
    if (!po.canReceive) {
      throw PosException('ဤ PO သည် ${po.status.label} ဖြစ်နေပါသည်။');
    }

    final supRows = await _db
        .customSelect(
          'SELECT * FROM suppliers WHERE id = ? LIMIT 1',
          variables: [Variable.withString(po.supplierId)],
        )
        .get();
    if (supRows.isEmpty) {
      throw const PosException('Supplier မတွေ့ပါ။');
    }
    final supplier = _rowToSupplier(supRows.first);

    final inputById = {for (final i in items) i.purchaseOrderItemId: i};
    final products = await getProducts();
    final productById = {for (final p in products) p.id: p};

    final now = DateTime.now();
    final updatedItems = <PurchaseOrderItem>[];
    final costUpdates = <CostUpdateSummary>[];
    var batchReceivedValue = 0;

    for (final line in po.items) {
      final recvInput = inputById[line.id];
      if (recvInput == null || recvInput.receiveQty <= 0) {
        updatedItems.add(line);
        continue;
      }
      final qty = recvInput.receiveQty;
      if (qty > line.remainingQty + 0.0001) {
        throw PosException(
          '${line.productName} လက်ခံမည့်အရေအတွက်သည် ကျန်ရှိအော်ဒါ (${line.remainingQty} ${line.unitName}) ထက် မကျော်ရပါ။',
        );
      }

      final effectiveUnitCost = recvInput.unitCostOverride ?? line.unitCost;
      if (effectiveUnitCost < 0) {
        throw const PosException('အရင်းဈေးသည် 0 ထက် မနည်းရပါ။');
      }

      final product = productById[line.productId];
      if (product == null) {
        throw PosException(
          '${line.productName} ကို ကုန်ပစ္စည်းစာရင်းတွင် မတွေ့ပါ။',
        );
      }

      final receivedBaseQty = qty * line.conversionToBase;
      final incomingCostTotal = (qty * effectiveUnitCost).round();
      batchReceivedValue += incomingCostTotal;

      final newWeightedCost = _wacCalculator.execute(
        currentStockBase: product.stockOnHand,
        currentCostPrice: product.costPrice,
        receivedBaseQty: receivedBaseQty,
        totalIncomingCostMmk: incomingCostTotal,
      );
      final nextStock = product.stockOnHand + receivedBaseQty;

      await _db.customStatement(
        'UPDATE products SET stock_on_hand = ?, cost_price = ? WHERE id = ?',
        [nextStock, newWeightedCost, product.id],
      );

      // Update cached copy in case the same product appears on multiple PO lines.
      productById[product.id] = product.copyWith(
        stockOnHand: nextStock,
        costPrice: newWeightedCost,
      );

      final incomingBaseCost = receivedBaseQty > 0
          ? (incomingCostTotal / receivedBaseQty).round()
          : 0;
      costUpdates.add(
        CostUpdateSummary(
          productId: product.id,
          productName: product.name,
          previousQty: product.stockOnHand,
          receivedBaseQty: receivedBaseQty,
          previousCostPrice: product.costPrice,
          incomingBaseUnitCost: incomingBaseCost,
          newWeightedCostPrice: newWeightedCost,
        ),
      );

      await _db.customStatement(
        '''
        INSERT INTO stock_movements (
          id, product_id, product_name, sku, base_unit_name, movement_type,
          qty_change, balance_after, note, created_by, sync_status, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          'mov-${UuidGenerator.v7()}',
          product.id,
          product.name,
          product.sku,
          product.baseUnitName,
          StockAdjustmentType.purchaseReceive.apiValue,
          receivedBaseQty,
          nextStock,
          '${po.poNumber} • ${po.supplierName} • အရင်း ${product.costPrice}→$newWeightedCost ကျပ်',
          session.fullName,
          SyncStatus.synced.apiValue,
          now.toIso8601String(),
        ],
      );

      final nextReceivedQty = (line.receivedQty + qty).clamp(
        0.0,
        line.orderedQty,
      );
      updatedItems.add(
        line.copyWith(
          receivedQty: nextReceivedQty,
          unitCost: effectiveUnitCost,
        ),
      );
    }

    if (costUpdates.isEmpty) {
      throw const PosException('လက်ခံမည့် ပစ္စည်းအရေအတွက် ထည့်သွင်းပါ။');
    }

    final nextOrderedTotal = updatedItems.fold<int>(
      0,
      (sum, i) => sum + i.lineTotal,
    );
    final nextReceivedAmount = po.receivedAmount + batchReceivedValue;
    final poRemainingDueAfterReceive = (nextReceivedAmount - po.paidAmount)
        .clamp(0, 1 << 60);
    if (paidNow > poRemainingDueAfterReceive) {
      throw PosException(
        'ပေးချေငွေသည် ဤ PO ပေးရန်ကျန်ငွေ ($poRemainingDueAfterReceive ကျပ်) ထက် မကျော်ရပါ။',
      );
    }

    final nextPaidAmount = po.paidAmount + paidNow;
    final allReceived = updatedItems.every((i) => i.isFullyReceived);
    final nextStatus = allReceived
        ? PurchaseOrderStatus.received
        : PurchaseOrderStatus.partiallyReceived;

    await _db.customStatement(
      '''
      UPDATE purchase_orders
      SET status = ?,
          items_json = ?,
          ordered_total_amount = ?,
          received_amount = ?,
          paid_amount = ?,
          received_at = ?
      WHERE id = ?
      ''',
      [
        nextStatus.apiValue,
        _encodePoItems(updatedItems),
        nextOrderedTotal,
        nextReceivedAmount,
        nextPaidAmount,
        now.toIso8601String(),
        po.id,
      ],
    );

    final cleanRef = referenceNo?.trim().isNotEmpty == true
        ? referenceNo!.trim()
        : null;
    final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

    // Update Accounts Payable (AP) ledger:
    // 1. Record received goods value as payable increase
    var runningPayable = supplier.payableBalance + batchReceivedValue;
    await _db.customStatement(
      '''
      INSERT INTO supplier_ledger (
        id, supplier_id, supplier_name, type, amount, balance_after,
        payment_method, reference_no, purchase_order_id, po_number, note,
        actor_user_id, actor_name, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        UuidGenerator.v7(),
        supplier.id,
        supplier.name,
        SupplierTransactionType.purchaseReceive.apiValue,
        batchReceivedValue,
        runningPayable,
        null,
        null,
        po.id,
        po.poNumber,
        cleanNote ?? '${costUpdates.length} မျိုး ကုန်အဝင်လက်ခံ',
        session.userId,
        session.fullName,
        now.toIso8601String(),
      ],
    );

    // 2. Record immediate payment if paidNow > 0
    if (paidNow > 0) {
      runningPayable = (runningPayable - paidNow).clamp(0, 1 << 60);
      final payAt = now.add(const Duration(milliseconds: 1));
      await _db.customStatement(
        '''
        INSERT INTO supplier_ledger (
          id, supplier_id, supplier_name, type, amount, balance_after,
          payment_method, reference_no, purchase_order_id, po_number, note,
          actor_user_id, actor_name, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          UuidGenerator.v7(),
          supplier.id,
          supplier.name,
          SupplierTransactionType.payment.apiValue,
          paidNow,
          runningPayable,
          paymentMethod.apiValue,
          cleanRef,
          po.id,
          po.poNumber,
          cleanNote ?? 'PO လက်ခံစဉ် ငွေပေးချေမှု',
          session.userId,
          session.fullName,
          payAt.toIso8601String(),
        ],
      );

      await _recordSupplierCashOutIfCashInTx(
        session: session,
        amount: paidNow,
        paymentMethod: paymentMethod,
        reason: 'Supplier ပေးငွေ (${supplier.name} • ${po.poNumber})',
        note: cleanNote ?? cleanRef,
        createdAt: payAt,
      );
    }

    await _db.customStatement(
      'UPDATE suppliers SET payable_balance = ? WHERE id = ?',
      [runningPayable, supplier.id],
    );

    final cogsSummary = costUpdates
        .map(
          (c) =>
              '${c.productName}: ${c.previousCostPrice}→${c.newWeightedCostPrice}',
        )
        .take(3)
        .join(', ');
    await _insertAuditLogRow(
      AuditLogEntry(
        id: UuidGenerator.v7(),
        action: AuditActionType.purchaseStockReceived,
        actorUserId: session.userId,
        actorName: session.fullName,
        actorRole: session.role,
        targetId: po.poNumber,
        amountMmk: batchReceivedValue,
        reason: cleanNote,
        details:
            '${po.poNumber} (${supplier.name}) လက်ခံ: $batchReceivedValue ကျပ် • ပေးငွေ: $paidNow ကျပ် • COGS [$cogsSummary]',
        createdAt: now,
      ),
    );

    final updatedOrder = PurchaseOrder(
      id: po.id,
      poNumber: po.poNumber,
      supplierId: po.supplierId,
      supplierName: po.supplierName,
      status: nextStatus,
      items: updatedItems,
      orderedTotalAmount: nextOrderedTotal,
      receivedAmount: nextReceivedAmount,
      paidAmount: nextPaidAmount,
      note: po.note,
      createdBy: po.createdBy,
      createdAt: po.createdAt,
      receivedAt: now,
    );

    return (order: updatedOrder, costUpdates: costUpdates);
  }

  Future<PurchaseOrder> cancelLocalPurchaseOrder({
    required UserSession session,
    required String purchaseOrderId,
    String? reason,
  }) async {
    if (!session.role.canManageSuppliersAndPurchases) {
      throw const PosException('PO ပယ်ဖျက်ခွင့် မရှိပါ။');
    }
    return _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM purchase_orders WHERE id = ? LIMIT 1',
            variables: [Variable.withString(purchaseOrderId)],
          )
          .get();
      if (rows.isEmpty) {
        throw const PosException('အဝယ်အော်ဒါ (PO) မတွေ့ပါ။');
      }
      final po = _rowToPurchaseOrder(rows.first);
      if (!po.canCancel) {
        throw const PosException('လက်ခံပြီးသား PO ကို ပယ်ဖျက်၍ မရပါ။');
      }
      await _db.customStatement(
        'UPDATE purchase_orders SET status = ? WHERE id = ?',
        [PurchaseOrderStatus.cancelled.apiValue, po.id],
      );
      return PurchaseOrder(
        id: po.id,
        poNumber: po.poNumber,
        supplierId: po.supplierId,
        supplierName: po.supplierName,
        status: PurchaseOrderStatus.cancelled,
        items: po.items,
        orderedTotalAmount: po.orderedTotalAmount,
        receivedAmount: po.receivedAmount,
        paidAmount: po.paidAmount,
        note: po.note,
        createdBy: po.createdBy,
        createdAt: po.createdAt,
        receivedAt: po.receivedAt,
      );
    });
  }

  Future<SupplierLedgerEntry> recordLocalSupplierPayment({
    required UserSession session,
    required String supplierId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? purchaseOrderId,
    String? referenceNo,
    String? note,
  }) async {
    if (!session.role.canRecordSupplierPayment) {
      throw const PosException(
        'Supplier ပေးရန်ကျန်ငွေ ပေးချေရန် Manager/Owner ခွင့်ပြုချက် လိုအပ်ပါသည်။',
      );
    }
    if (amount <= 0) {
      throw const PosException('ပေးချေငွေပမာဏသည် 0 ထက် ကြီးရပါမည်။');
    }
    if (paymentMethod == PaymentMethod.credit) {
      throw const PosException(
        'ငွေပေးချေမှုနည်းလမ်း (ငွေသား/ဘဏ်/ပိုက်ဆံအိတ်) ရွေးချယ်ပါ။',
      );
    }

    return _db.transaction(() async {
      final supRows = await _db
          .customSelect(
            'SELECT * FROM suppliers WHERE id = ? LIMIT 1',
            variables: [Variable.withString(supplierId)],
          )
          .get();
      if (supRows.isEmpty) {
        throw const PosException('Supplier မတွေ့ပါ။');
      }
      final supplier = _rowToSupplier(supRows.first);
      if (supplier.payableBalance <= 0) {
        throw const PosException('ဤ Supplier ထံ ပေးရန်ကျန်ငွေ မရှိပါ။');
      }
      if (amount > supplier.payableBalance) {
        throw PosException(
          'ပေးချေငွေသည် လက်ရှိပေးရန်ကျန် (${supplier.payableBalance} ကျပ်) ထက် မကျော်ရပါ။',
        );
      }

      String? linkedPoNumber;
      var remainingToAllocate = amount;

      if (purchaseOrderId != null) {
        final poRows = await _db
            .customSelect(
              'SELECT * FROM purchase_orders WHERE id = ? AND supplier_id = ? LIMIT 1',
              variables: [
                Variable.withString(purchaseOrderId),
                Variable.withString(supplierId),
              ],
            )
            .get();
        if (poRows.isNotEmpty) {
          final po = _rowToPurchaseOrder(poRows.first);
          linkedPoNumber = po.poNumber;
          final allocate = remainingToAllocate.clamp(0, po.balanceDue);
          if (allocate > 0) {
            await _db.customStatement(
              'UPDATE purchase_orders SET paid_amount = ? WHERE id = ?',
              [po.paidAmount + allocate, po.id],
            );
            remainingToAllocate -= allocate;
          }
        }
      }

      // Allocate any remaining payment across oldest unpaid POs for this supplier.
      if (remainingToAllocate > 0) {
        final openPoRows = await _db
            .customSelect(
              'SELECT * FROM purchase_orders WHERE supplier_id = ? AND received_amount > paid_amount ORDER BY created_at ASC',
              variables: [Variable.withString(supplierId)],
            )
            .get();
        for (final row in openPoRows) {
          if (remainingToAllocate <= 0) break;
          final po = _rowToPurchaseOrder(row);
          if (purchaseOrderId != null && po.id == purchaseOrderId) continue;
          final allocate = remainingToAllocate.clamp(0, po.balanceDue);
          if (allocate > 0) {
            await _db.customStatement(
              'UPDATE purchase_orders SET paid_amount = ? WHERE id = ?',
              [po.paidAmount + allocate, po.id],
            );
            remainingToAllocate -= allocate;
          }
        }
      }

      final now = DateTime.now();
      final nextPayable = supplier.payableBalance - amount;
      final cleanRef = referenceNo?.trim().isNotEmpty == true
          ? referenceNo!.trim()
          : null;
      final cleanNote = note?.trim().isNotEmpty == true ? note!.trim() : null;

      await _db.customStatement(
        'UPDATE suppliers SET payable_balance = ? WHERE id = ?',
        [nextPayable, supplier.id],
      );

      final entryId = UuidGenerator.v7();
      await _db.customStatement(
        '''
        INSERT INTO supplier_ledger (
          id, supplier_id, supplier_name, type, amount, balance_after,
          payment_method, reference_no, purchase_order_id, po_number, note,
          actor_user_id, actor_name, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          entryId,
          supplier.id,
          supplier.name,
          SupplierTransactionType.payment.apiValue,
          amount,
          nextPayable,
          paymentMethod.apiValue,
          cleanRef,
          purchaseOrderId,
          linkedPoNumber,
          cleanNote,
          session.userId,
          session.fullName,
          now.toIso8601String(),
        ],
      );

      await _insertAuditLogRow(
        AuditLogEntry(
          id: UuidGenerator.v7(),
          action: AuditActionType.supplierPayment,
          actorUserId: session.userId,
          actorName: session.fullName,
          actorRole: session.role,
          targetId: supplier.id,
          amountMmk: amount,
          reason: cleanNote ?? cleanRef,
          details:
              '${supplier.name} AP ပေးချေမှု ($amount ကျပ် • ${paymentMethod.label} → ကျန် $nextPayable ကျပ်)',
          createdAt: now,
        ),
      );

      await _recordSupplierCashOutIfCashInTx(
        session: session,
        amount: amount,
        paymentMethod: paymentMethod,
        reason: 'Supplier ပေးငွေ (${supplier.name})',
        note: cleanNote ?? cleanRef,
        createdAt: now,
      );

      return SupplierLedgerEntry(
        id: entryId,
        supplierId: supplier.id,
        supplierName: supplier.name,
        type: SupplierTransactionType.payment,
        amount: amount,
        balanceAfter: nextPayable,
        paymentMethod: paymentMethod,
        referenceNo: cleanRef,
        purchaseOrderId: purchaseOrderId,
        poNumber: linkedPoNumber,
        note: cleanNote,
        actorUserId: session.userId,
        actorName: session.fullName,
        createdAt: now,
      );
    });
  }

  Future<void> _recordSupplierCashOutIfCashInTx({
    required UserSession session,
    required int amount,
    required PaymentMethod paymentMethod,
    required String reason,
    String? note,
    required DateTime createdAt,
  }) async {
    if (paymentMethod != PaymentMethod.cash || amount <= 0) return;
    final openShiftRows = await _db
        .customSelect(
          "SELECT id FROM shifts WHERE counter_id = ? AND status = 'OPEN' LIMIT 1",
          variables: [Variable.withString(session.counter.id)],
        )
        .get();
    if (openShiftRows.isEmpty) return;

    final openShiftId = openShiftRows.first.read<String>('id');
    await _db.customStatement(
      '''
      INSERT INTO cash_drawer_movements (
        id, shift_id, type, amount, reason, note,
        actor_user_id, actor_name, actor_role, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        UuidGenerator.v7(),
        openShiftId,
        CashMovementType.cashOut.apiValue,
        amount,
        reason,
        note,
        session.userId,
        session.fullName,
        session.role.apiValue,
        createdAt.toIso8601String(),
      ],
    );
  }

  Future<List<SupplierLedgerEntry>> getSupplierLedger({
    String? supplierId,
    int limit = 100,
  }) async {
    final rows = supplierId != null
        ? await _db
              .customSelect(
                'SELECT * FROM supplier_ledger WHERE supplier_id = ? ORDER BY created_at DESC LIMIT ?',
                variables: [
                  Variable.withString(supplierId),
                  Variable.withInt(limit),
                ],
              )
              .get()
        : await _db
              .customSelect(
                'SELECT * FROM supplier_ledger ORDER BY created_at DESC LIMIT ?',
                variables: [Variable.withInt(limit)],
              )
              .get();

    return rows
        .map(
          (r) => SupplierLedgerEntry(
            id: r.read<String>('id'),
            supplierId: r.read<String>('supplier_id'),
            supplierName: r.read<String>('supplier_name'),
            type: SupplierTransactionType.fromApi(r.read<String>('type')),
            amount: _readMoney(r, 'amount'),
            balanceAfter: _readMoney(r, 'balance_after'),
            paymentMethod: () {
              final raw = r.readNullable<String>('payment_method');
              return raw != null ? PaymentMethod.fromApi(raw) : null;
            }(),
            referenceNo: r.readNullable<String>('reference_no'),
            purchaseOrderId: r.readNullable<String>('purchase_order_id'),
            poNumber: r.readNullable<String>('po_number'),
            note: r.readNullable<String>('note'),
            actorUserId: r.read<String>('actor_user_id'),
            actorName: r.read<String>('actor_name'),
            createdAt: DateTime.parse(r.read<String>('created_at')),
          ),
        )
        .toList();
  }
}

class _TopProductAgg {
  _TopProductAgg({
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.qtySold,
    required this.revenueAmount,
    required this.costAmount,
  });

  final String productId;
  final String productName;
  final String unitName;
  double qtySold;
  int revenueAmount;
  int costAmount;
}
