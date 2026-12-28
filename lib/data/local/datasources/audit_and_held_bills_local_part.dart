part of '../pos_local_datasource.dart';

mixin _AuditAndHeldBillsLocalMixin on _PosLocalDataSourceBase {
  Future<void> insertAuditLog(AuditLogEntry entry) async {
    await _db.transaction(() async {
      await _insertAuditLogRow(entry);
    });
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
}
