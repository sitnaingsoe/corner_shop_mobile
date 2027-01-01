part of '../pos_local_datasource.dart';

mixin _CatalogLocalMixin on _PosLocalDataSourceBase {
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
    final rows = await _db.customSelect('SELECT * FROM categories ORDER BY rowid DESC').get();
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

  Future<void> deleteCategory(String categoryId) async {
    await _db.transaction(() async {
      await _db.customStatement(
        'UPDATE products SET category_id = NULL WHERE category_id = ?',
        [categoryId],
      );
      await _db.customStatement(
        'DELETE FROM categories WHERE id = ?',
        [categoryId],
      );
    });
  }

  Future<List<String>> getUnitsForBusinessType(
    StoreBusinessType businessType,
  ) async {
    final rows = await _db
        .customSelect(
          'SELECT name, is_deleted FROM shop_units '
          'WHERE business_type = ? ORDER BY created_at ASC, rowid ASC',
          variables: [Variable<String>(businessType.apiValue)],
        )
        .get();

    final deletedLower = <String>{};
    final customAdded = <String>[];
    for (final row in rows) {
      final name = row.read<String>('name').trim();
      if (name.isEmpty) continue;
      if (row.read<int>('is_deleted') == 1) {
        deletedLower.add(name.toLowerCase());
      } else {
        customAdded.add(name);
      }
    }

    final result = <String>[];
    final seenLower = <String>{};
    for (final preset in businessType.unitPresets) {
      final key = preset.trim().toLowerCase();
      if (deletedLower.contains(key)) continue;
      if (seenLower.add(key)) {
        result.add(preset);
      }
    }
    for (final custom in customAdded) {
      final key = custom.trim().toLowerCase();
      if (deletedLower.contains(key)) continue;
      if (seenLower.add(key)) {
        result.add(custom);
      }
    }
    return result;
  }

  Future<void> createShopUnit({
    required StoreBusinessType businessType,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const PosException(
        'ယူနစ်အမည် ထည့်သွင်းပါ။',
        code: 'INVALID_UNIT',
      );
    }
    await _db.customStatement(
      'INSERT OR REPLACE INTO shop_units (name, business_type, is_deleted, created_at) '
      'VALUES (?, ?, 0, ?)',
      [trimmed, businessType.apiValue, DateTime.now().toIso8601String()],
    );
  }

  Future<void> deleteShopUnit({
    required StoreBusinessType businessType,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;

    final inUseRows = await _db
        .customSelect(
          'SELECT COUNT(*) AS cnt FROM products '
          'WHERE archived_at IS NULL AND LOWER(TRIM(base_unit_name)) = LOWER(?)',
          variables: [Variable<String>(trimmed)],
        )
        .get();
    final inUseCount = inUseRows.first.read<int>('cnt');
    if (inUseCount > 0) {
      throw PosException(
        '"$trimmed" ယူနစ်ကို ပစ္စည်း $inUseCount ခုတွင် အသုံးပြုနေသောကြောင့် ဖျက်၍မရပါ။',
        code: 'UNIT_IN_USE',
      );
    }

    final currentUnits = await getUnitsForBusinessType(businessType);
    if (currentUnits.length <= 1 &&
        currentUnits.any((u) => u.trim().toLowerCase() == trimmed.toLowerCase())) {
      throw const PosException(
        'ယူနစ် အနည်းဆုံး ၁ ခု ကျန်ရှိရပါမည်။',
        code: 'LAST_UNIT',
      );
    }

    final isPreset = businessType.unitPresets.any(
      (p) => p.trim().toLowerCase() == trimmed.toLowerCase(),
    );
    if (isPreset) {
      await _db.customStatement(
        'INSERT OR REPLACE INTO shop_units (name, business_type, is_deleted, created_at) '
        'VALUES (?, ?, 1, ?)',
        [trimmed, businessType.apiValue, DateTime.now().toIso8601String()],
      );
    } else {
      await _db.customStatement(
        'DELETE FROM shop_units WHERE business_type = ? AND LOWER(TRIM(name)) = LOWER(?)',
        [businessType.apiValue, trimmed],
      );
    }
  }

  Future<void> restoreDefaultShopUnits(StoreBusinessType businessType) async {
    await _db.customStatement(
      'DELETE FROM shop_units WHERE business_type = ? AND is_deleted = 1',
      [businessType.apiValue],
    );
  }

  /// Active products only. Archived products stay in the database for sales
  /// history but are hidden from POS search and sale screens.
  Future<List<Product>> getProducts() async {
    final rows = await _db
        .customSelect('SELECT * FROM products WHERE archived_at IS NULL ORDER BY rowid DESC')
        .get();
    return rows.map(_rowToProduct).toList();
  }

  /// Every product, including archived ones.
  Future<List<Product>> getAllProducts() async {
    final rows = await _db.customSelect('SELECT * FROM products ORDER BY rowid DESC').get();
    return rows.map(_rowToProduct).toList();
  }

  /// Loads only the requested products by [ids] instead of scanning the entire
  /// catalog (and decoding unrelated `photo_base64` blobs) on hot write paths.
  Future<Map<String, Product>> _getProductsByIds(
    Iterable<String> ids, {
    bool includeArchived = false,
  }) async {
    final uniqueIds = ids
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (uniqueIds.isEmpty) return const <String, Product>{};

    final result = <String, Product>{};
    const chunkSize = 200;
    for (var i = 0; i < uniqueIds.length; i += chunkSize) {
      final chunk = uniqueIds.sublist(
        i,
        i + chunkSize > uniqueIds.length ? uniqueIds.length : i + chunkSize,
      );
      final placeholders = List.filled(chunk.length, '?').join(', ');
      final archiveClause = includeArchived ? '' : ' AND archived_at IS NULL';
      final rows = await _db
          .customSelect(
            'SELECT * FROM products WHERE id IN ($placeholders)$archiveClause',
            variables: chunk.map(Variable.withString).toList(growable: false),
          )
          .get();
      for (final row in rows) {
        final product = _rowToProduct(row);
        result[product.id] = product;
      }
    }
    return result;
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
    final seenUnitIds = <String>{};
    final units = <ProductUnit>[];
    for (var i = 0; i < rawUnits.length; i++) {
      final u = rawUnits[i];
      var unitId = (u['id'] as String).trim();
      if (unitId.isEmpty || !seenUnitIds.add(unitId)) {
        var suffix = i + 1;
        while (!seenUnitIds.add('$unitId-$suffix')) {
          suffix++;
        }
        unitId = '$unitId-$suffix';
      }
      units.add(
        ProductUnit(
          id: unitId,
          unitName: u['unitName'] as String,
          conversionToBase: (u['conversionToBase'] as num).toDouble(),
          isBase: u['isBase'] as bool,
          retailPrice: _toMoneyInt(u['retailPrice']),
          wholesalePrice: _toMoneyInt(u['wholesalePrice']),
        ),
      );
    }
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
      units: units,
      brand: r.data.containsKey('brand')
          ? r.readNullable<String>('brand')
          : null,
      warrantyMonths: r.data.containsKey('warranty_months')
          ? _readMoney(r, 'warranty_months')
          : 0,
      dimensions: r.data.containsKey('dimensions')
          ? r.readNullable<String>('dimensions')
          : null,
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
      final escapedId = productId
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final salesRows = await _db
          .customSelect(
            r"SELECT 1 AS found FROM sales WHERE items_json LIKE ? ESCAPE '\' LIMIT 1",
            variables: [
              Variable.withString('%"productId":"$escapedId"%'),
            ],
          )
          .get();
      if (salesRows.isNotEmpty) {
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
    final usedIds = <String>{baseUnitId};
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
      final existingId = extra.id?.trim();
      String id;
      if (existingId != null &&
          existingId.isNotEmpty &&
          !usedIds.contains(existingId)) {
        id = existingId;
      } else {
        do {
          final randTail = UuidGenerator.v7().replaceAll('-', '').substring(18);
          id = 'u-$productId-pkg-${seq++}-$randTail';
        } while (usedIds.contains(id));
      }
      usedIds.add(id);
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
    String? brand,
    int warrantyMonths = 0,
    String? dimensions,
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
        variant_group_id, variant_group_name, variant_color, variant_size, variant_flavor,
        brand, warranty_months, dimensions
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
        brand?.trim().isNotEmpty == true ? brand!.trim() : null,
        warrantyMonths < 0 ? 0 : warrantyMonths,
        dimensions?.trim().isNotEmpty == true ? dimensions!.trim() : null,
      ],
    );
  }

  static const int _maxProductPhotoBase64Length = 5 * 1024 * 1024;

  Future<void> updateProductPhoto(String productId, String? photoBase64) async {
    if (photoBase64 != null &&
        photoBase64.length > _maxProductPhotoBase64Length) {
      throw const PosException(
        'ပုံဖိုင်အရွယ်အစား အလွန်ကြီးနေပါသည်။ ပိုသေးသောပုံကို ရွေးချယ်ပါ။',
        code: 'PHOTO_TOO_LARGE',
      );
    }
    await _db.customStatement(
      'UPDATE products SET photo_base64 = ? WHERE id = ?',
      [photoBase64, productId],
    );
  }

  Future<String> updateLocalProduct(UpdateProductInput input) async {
    return _db.transaction(() async {
      final byId = await _getProductsByIds([input.productId]);
      final existing = byId[input.productId];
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
      final newBrand = input.brand != null
          ? (input.brand!.trim().isNotEmpty ? input.brand!.trim() : null)
          : existing.brand;
      final newWarrantyMonths = input.warrantyMonths != null
          ? (input.warrantyMonths! < 0 ? 0 : input.warrantyMonths!)
          : existing.warrantyMonths;
      final newDimensions = input.dimensions != null
          ? (input.dimensions!.trim().isNotEmpty
                ? input.dimensions!.trim()
                : null)
          : existing.dimensions;

      await _db.customStatement(
        '''
        UPDATE products
        SET sku = ?, name = ?, category_id = ?, base_unit_name = ?,
            barcodes_json = ?, units_json = ?, cost_price = ?,
            low_stock_threshold = ?, photo_base64 = ?,
            brand = ?, warranty_months = ?, dimensions = ?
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
          newBrand,
          newWarrantyMonths,
          newDimensions,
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
            extraUnits: v.extraUnits ?? input.extraUnits,
            brand: input.brand,
            warrantyMonths: input.warrantyMonths,
            dimensions: input.dimensions,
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
        brand: input.brand,
        warrantyMonths: input.warrantyMonths,
        dimensions: input.dimensions,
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
}
