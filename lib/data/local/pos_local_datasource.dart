import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/entities/account_entities.dart';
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
import 'datasources/local_datasource_interfaces.dart';

export 'datasources/local_datasource_interfaces.dart';

part 'datasources/catalog_local_part.dart';
part 'datasources/inventory_local_part.dart';
part 'datasources/credit_local_part.dart';
part 'datasources/sales_local_part.dart';
part 'datasources/audit_and_held_bills_local_part.dart';
part 'datasources/shift_local_part.dart';
part 'datasources/purchase_local_part.dart';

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

int _toMoneyInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

int _readMoney(QueryRow row, String column) {
  return _toMoneyInt(row.data[column]);
}

abstract class _PosLocalDataSourceBase {
  _PosLocalDataSourceBase(this._db);

  final AppDatabase _db;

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

  String _formatExpiryDateIso(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _insertStockBatchInTx({
    required String productId,
    required String sku,
    required String productName,
    required String baseUnitName,
    required DateTime expiryDate,
    required double qtyBase,
    required String sourceType,
    String? sourceRef,
    String? batchNo,
    required String createdBy,
    required DateTime createdAt,
  }) async {
    if (qtyBase <= 0) return;
    await _db.customStatement(
      '''
      INSERT INTO stock_batches (
        id, product_id, sku, product_name, base_unit_name, batch_no,
        expiry_date, qty_received, qty_remaining, source_type, source_ref,
        created_by, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        'bat-${UuidGenerator.v7()}',
        productId,
        sku,
        productName,
        baseUnitName,
        batchNo?.trim().isNotEmpty == true ? batchNo!.trim() : null,
        _formatExpiryDateIso(expiryDate),
        qtyBase,
        qtyBase,
        sourceType,
        sourceRef?.trim().isNotEmpty == true ? sourceRef!.trim() : null,
        createdBy,
        createdAt.toIso8601String(),
      ],
    );
  }

  /// Deducts [qtyToConsume] from active stock batches in FEFO
  /// (First-Expired, First-Out) order.
  Future<void> _consumeStockBatchesFefoInTx(
    String productId,
    double qtyToConsume,
  ) async {
    var remaining = qtyToConsume;
    if (remaining <= 0) return;
    final rows = await _db
        .customSelect(
          '''
          SELECT id, qty_remaining FROM stock_batches
          WHERE product_id = ? AND qty_remaining > 0.0001
          ORDER BY expiry_date ASC, created_at ASC
          ''',
          variables: [Variable.withString(productId)],
        )
        .get();
    for (final r in rows) {
      if (remaining <= 0.0001) break;
      final batchId = r.read<String>('id');
      final batchQty = r.read<double>('qty_remaining');
      final take = remaining >= batchQty ? batchQty : remaining;
      final nextQty = (batchQty - take).clamp(0.0, double.infinity);
      await _db.customStatement(
        'UPDATE stock_batches SET qty_remaining = ? WHERE id = ?',
        [nextQty < 0.0001 ? 0.0 : nextQty, batchId],
      );
      remaining -= take;
    }
  }
}

class PosLocalDataSource extends _PosLocalDataSourceBase
    with
        _CatalogLocalMixin,
        _InventoryLocalMixin,
        _CreditLocalMixin,
        _SalesLocalMixin,
        _AuditAndHeldBillsLocalMixin,
        _ShiftLocalMixin,
        _PurchaseLocalMixin
    implements
        AuditLocalDataSource,
        HeldBillsLocalDataSource,
        CatalogLocalDataSource,
        InventoryLocalDataSource,
        CreditLocalDataSource,
        SalesLocalDataSource,
        ShiftLocalDataSource,
        PurchaseLocalDataSource {
  PosLocalDataSource(super.db);
}
