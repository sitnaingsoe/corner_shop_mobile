part of '../pos_local_datasource.dart';

mixin _ShiftLocalMixin on _PosLocalDataSourceBase, _SalesLocalMixin {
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

      if (type == CashMovementType.cashOut) {
        final liveReport = await _buildShiftReportInTx(shift);
        final availableCash = liveReport.expectedCash;
        if (amount > availableCash) {
          if (availableCash <= 0) {
            throw const PosException(
              'အံဆွဲထဲတွင် ထုတ်ယူနိုင်သော ငွေသား မရှိပါ။ အရင်ဆုံး ငွေသွင်း (Cash In) မှတ်တမ်းတင်ပါ။',
            );
          }
          throw PosException(
            'အံဆွဲထဲရှိ ငွေသား ($availableCash ကျပ်) ထက် ပို၍ ငွေထုတ်၍ မရပါ။',
          );
        }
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
}
