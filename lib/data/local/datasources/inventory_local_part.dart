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
    DateTime? expiryDate,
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
      final rawNote = note?.trim().isNotEmpty == true ? note!.trim() : null;
      final expTag = (qtyChange > 0 && expiryDate != null)
          ? 'EXP: ${_formatExpiryDateIso(expiryDate)}'
          : null;
      final cleanNote = expTag == null
          ? rawNote
          : (rawNote == null ? expTag : '$rawNote • $expTag');

      if (qtyChange > 0 && expiryDate != null) {
        await _insertStockBatchInTx(
          productId: product.id,
          sku: product.sku,
          productName: product.name,
          baseUnitName: product.baseUnitName,
          expiryDate: expiryDate,
          qtyBase: qtyChange,
          sourceType: 'STOCK_IN',
          sourceRef: rawNote,
          createdBy: session.fullName,
          createdAt: now,
        );
      } else if (qtyChange < 0) {
        await _consumeStockBatchesFefoInTx(product.id, qtyChange.abs());
      }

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
      final expiryRows = await _db
          .customSelect(
            '''
            SELECT product_id, MIN(expiry_date) AS nearest_expiry
            FROM stock_batches
            WHERE qty_remaining > 0.0001
            GROUP BY product_id
            ''',
          )
          .get();
      final nearestExpiryByProduct = <String, DateTime>{};
      for (final row in expiryRows) {
        final raw = row.readNullable<String>('nearest_expiry');
        if (raw != null && raw.isNotEmpty) {
          final parsed = DateTime.tryParse(raw);
          if (parsed != null) {
            nearestExpiryByProduct[row.read<String>('product_id')] = parsed;
          }
        }
      }
      final items = productRows.map((r) {
        final barcodes = (jsonDecode(
          r.read<String>('barcodes_json'),
        ) as List<dynamic>).cast<String>();
        final productId = r.read<String>('id');
        return InventoryItem(
          productId: productId,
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
          nearestExpiryDate: nearestExpiryByProduct[productId],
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

  Future<List<ExpiringStockItem>> getLocalExpiringStockItems({
    int withinDays = 30,
  }) async {
    final now = DateTime.now();
    final cutoff = DateTime(now.year, now.month, now.day)
        .add(Duration(days: withinDays < 0 ? 0 : withinDays));
    final cutoffIso = _formatExpiryDateIso(cutoff);

    final rows = await _db
        .customSelect(
          '''
          SELECT
            b.id,
            b.product_id,
            p.sku,
            p.name AS product_name,
            p.base_unit_name,
            b.batch_no,
            b.expiry_date,
            b.qty_remaining,
            b.source_ref
          FROM stock_batches b
          INNER JOIN products p ON p.id = b.product_id
          WHERE p.archived_at IS NULL
            AND p.stock_on_hand > 0.0001
            AND b.qty_remaining > 0.0001
            AND b.expiry_date <= ?
          ORDER BY b.expiry_date ASC, b.created_at ASC
          ''',
          variables: [Variable.withString(cutoffIso)],
        )
        .get();

    return rows
        .map(
          (r) => ExpiringStockItem(
            batchId: r.read<String>('id'),
            productId: r.read<String>('product_id'),
            sku: r.read<String>('sku'),
            productName: r.read<String>('product_name'),
            baseUnitName: r.read<String>('base_unit_name'),
            batchNo: r.readNullable<String>('batch_no'),
            expiryDate: DateTime.parse(r.read<String>('expiry_date')),
            qtyRemaining: r.read<double>('qty_remaining'),
            sourceRef: r.readNullable<String>('source_ref'),
          ),
        )
        .toList();
  }
}
