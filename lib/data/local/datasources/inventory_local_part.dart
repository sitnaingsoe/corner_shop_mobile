part of '../pos_local_datasource.dart';

mixin _InventoryLocalMixin on _PosLocalDataSourceBase, _CatalogLocalMixin {
  Future<List<StockMovement>> getStockMovementsForProduct(
    String productId, {
    int limit = 200,
  }) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM stock_movements WHERE product_id = ? ORDER BY created_at DESC, rowid DESC LIMIT ?',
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
          .customSelect('SELECT * FROM products ORDER BY rowid DESC')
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
            'SELECT * FROM stock_movements ORDER BY created_at DESC, rowid DESC LIMIT 300',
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
}
