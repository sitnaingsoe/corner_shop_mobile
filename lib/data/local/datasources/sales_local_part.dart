part of '../pos_local_datasource.dart';

mixin _SalesLocalMixin on _PosLocalDataSourceBase, _CatalogLocalMixin, _CreditLocalMixin {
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

      final byId = await _getProductsByIds(items.map((line) => line.product.id));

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
        await _consumeStockBatchesFefoInTx(current.id, entry.value);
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
        .customSelect('SELECT * FROM sales ORDER BY created_at DESC, rowid DESC')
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
      deliveryStatus: r.data.containsKey('delivery_status')
          ? DeliveryStatus.tryFromApi(r.readNullable<String>('delivery_status'))
          : null,
      deliveryAddress: r.data.containsKey('delivery_address')
          ? r.readNullable<String>('delivery_address')
          : null,
      deliveryDate: () {
        if (!r.data.containsKey('delivery_date')) return null;
        final raw = r.readNullable<String>('delivery_date');
        return raw != null ? DateTime.tryParse(raw) : null;
      }(),
      deliveryFee: r.data.containsKey('delivery_fee')
          ? _readMoney(r, 'delivery_fee')
          : 0,
    );
  }

  Future<SaleReceipt?> updateLocalSaleDelivery({
    required String saleId,
    DeliveryStatus? deliveryStatus,
    String? deliveryAddress,
    DateTime? deliveryDate,
    int? deliveryFee,
  }) async {
    return _db.transaction(() async {
      final rows = await _db
          .customSelect(
            'SELECT * FROM sales WHERE id = ? LIMIT 1',
            variables: [Variable.withString(saleId)],
          )
          .get();
      if (rows.isEmpty) return null;
      final current = _rowToSaleReceipt(rows.first);
      final nextStatus = deliveryStatus ?? current.deliveryStatus;
      final nextAddress = deliveryAddress != null
          ? (deliveryAddress.trim().isNotEmpty ? deliveryAddress.trim() : null)
          : current.deliveryAddress;
      final nextDate = deliveryDate ?? current.deliveryDate;
      final nextFee = deliveryFee != null
          ? (deliveryFee < 0 ? 0 : deliveryFee)
          : current.deliveryFee;

      await _db.customStatement(
        '''
        UPDATE sales
        SET delivery_status = ?, delivery_address = ?, delivery_date = ?, delivery_fee = ?
        WHERE id = ?
        ''',
        [
          nextStatus?.apiValue,
          nextAddress,
          nextDate?.toIso8601String(),
          nextFee,
          saleId,
        ],
      );
      return current.copyWith(
        deliveryStatus: nextStatus,
        deliveryAddress: nextAddress,
        deliveryDate: nextDate,
        deliveryFee: nextFee,
      );
    });
  }

  Future<DailySalesSummary> getLocalDailySummary({
    DateTime? date,
    DateTime? endDate,
  }) async {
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

    final rangeDays = rangeEnd.difference(rangeStart).inDays + 1;
    final prevStart = rangeStart.subtract(Duration(days: rangeDays));
    final prevEnd = rangeStart.subtract(const Duration(days: 1));
    bool isInPrevRange(DateTime dt) {
      final d = dt.toLocal();
      final day = DateTime(d.year, d.month, d.day);
      return !day.isBefore(prevStart) && !day.isAfter(prevEnd);
    }

    // Pad by +/-1 day in SQL so UTC and local ISO-8601 timestamps are both
    // safely captured via idx_sales_created_at without a full-table scan.
    final sqlFrom = prevStart
        .subtract(const Duration(days: 1))
        .toUtc()
        .toIso8601String();
    final sqlTo = rangeEnd
        .add(const Duration(days: 2))
        .toUtc()
        .toIso8601String();
    final saleRows = await _db
        .customSelect(
          'SELECT * FROM sales WHERE created_at >= ? AND created_at <= ? ORDER BY created_at DESC, rowid DESC',
          variables: [
            Variable.withString(sqlFrom),
            Variable.withString(sqlTo),
          ],
        )
        .get();
    final allCandidateSales = saleRows.map(_rowToSaleReceipt).toList();
    final daySales = allCandidateSales
        .where((s) => isInRange(s.createdAt))
        .toList();
    var prevTotal = 0;
    var hasPrevSales = false;
    for (final s in allCandidateSales) {
      if (s.status == SaleStatus.completed && isInPrevRange(s.createdAt)) {
        prevTotal += s.totalAmount;
        hasPrevSales = true;
      }
    }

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
          "SELECT amount, created_at FROM cash_drawer_movements WHERE type = 'CASH_OUT' AND created_at >= ? AND created_at <= ?",
          variables: [
            Variable.withString(sqlFrom),
            Variable.withString(sqlTo),
          ],
        )
        .get();
    int cashOutExpenses = 0;
    for (final row in movRows) {
      final dt = DateTime.tryParse(row.read<String>('created_at'));
      if (dt != null && isInRange(dt)) {
        cashOutExpenses += _readMoney(row, 'amount');
      }
    }

    final trendPoints = <SalesTrendPoint>[];
    final completedSales = daySales
        .where((s) => s.status == SaleStatus.completed)
        .toList();
    if (rangeDays == 1) {
      // 8 three-hour blocks for single-day peak-hour analysis.
      const slotLabels = [
        '0-3',
        '3-6',
        '6-9',
        '9-12',
        '12-15',
        '15-18',
        '18-21',
        '21-24',
      ];
      final slotAmount = List<int>.filled(8, 0);
      final slotCount = List<int>.filled(8, 0);
      for (final s in completedSales) {
        final slot = (s.createdAt.toLocal().hour ~/ 3).clamp(0, 7);
        slotAmount[slot] += s.totalAmount;
        slotCount[slot]++;
      }
      for (var i = 0; i < 8; i++) {
        trendPoints.add(
          SalesTrendPoint(
            label: slotLabels[i],
            amount: slotAmount[i],
            saleCount: slotCount[i],
          ),
        );
      }
    } else if (rangeDays <= 14) {
      for (var d = 0; d < rangeDays; d++) {
        final day = rangeStart.add(Duration(days: d));
        var amt = 0;
        var cnt = 0;
        for (final s in completedSales) {
          final local = s.createdAt.toLocal();
          if (local.year == day.year &&
              local.month == day.month &&
              local.day == day.day) {
            amt += s.totalAmount;
            cnt++;
          }
        }
        trendPoints.add(
          SalesTrendPoint(
            label:
                '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}',
            amount: amt,
            saleCount: cnt,
          ),
        );
      }
    } else {
      // Group longer ranges (> 14 days) into up to 7 evenly spaced buckets.
      final bucketSize = (rangeDays / 7).ceil().clamp(2, 31);
      for (var offset = 0; offset < rangeDays; offset += bucketSize) {
        final bStart = rangeStart.add(Duration(days: offset));
        final bEndOffset = (offset + bucketSize - 1).clamp(0, rangeDays - 1);
        final bEnd = rangeStart.add(Duration(days: bEndOffset));
        var amt = 0;
        var cnt = 0;
        for (final s in completedSales) {
          final local = s.createdAt.toLocal();
          final d = DateTime(local.year, local.month, local.day);
          if (!d.isBefore(bStart) && !d.isAfter(bEnd)) {
            amt += s.totalAmount;
            cnt++;
          }
        }
        trendPoints.add(
          SalesTrendPoint(
            label:
                '${bStart.day.toString().padLeft(2, '0')}/${bStart.month.toString().padLeft(2, '0')}',
            amount: amt,
            saleCount: cnt,
          ),
        );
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
      previousPeriodTotalAmount: hasPrevSales ? prevTotal : null,
      trendPoints: trendPoints,
      topSellingProducts: topProducts.take(8).toList(),
    );
  }

  Future<SaleReceipt> voidOrRefundLocalSale({
    required UserSession session,
    required String receiptId,
    required SaleStatus targetStatus,
    required String reason,
    required StaffMember approver,
    bool restockItems = true,
    Map<int, double>? partialRefundQtys,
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

      // Determine whether this is a partial refund or full void/refund.
      final effectiveRefundQtys = <int, double>{};
      var isPartial = false;
      if (partialRefundQtys != null && targetStatus == SaleStatus.refunded) {
        var totalRequested = 0.0;
        for (var i = 0; i < rawItems.length; i++) {
          final origQty = (rawItems[i]['qty'] as num?)?.toDouble() ?? 0;
          final reqQty = (partialRefundQtys[i] ?? 0).clamp(0.0, origQty);
          effectiveRefundQtys[i] = reqQty.toDouble();
          totalRequested += reqQty;
          if (origQty - reqQty > 1e-6) {
            isPartial = true;
          }
        }
        if (totalRequested <= 0) {
          throw const PosException('ပြန်အမ်းမည့် ပစ္စည်း အနည်းဆုံး ၁ ခု ရွေးချယ်ပါ။');
        }
      }

      final now = DateTime.now();
      final effectiveReason = restockItems
          ? cleanReason
          : '$cleanReason (Stock ပြန်မထည့်ပါ)';

      if (restockItems) {
        final itemProductIds = rawItems
            .map((item) => item['productId'] as String?)
            .whereType<String>();
        final productById = await _getProductsByIds(
          itemProductIds,
          includeArchived: true,
        );
        final runningBalance = <String, double>{
          for (final entry in productById.entries)
            entry.key: entry.value.stockOnHand,
        };

        for (var i = 0; i < rawItems.length; i++) {
          final item = rawItems[i];
          final productId = item['productId'] as String?;
          if (productId == null) continue;
          final product = productById[productId];
          if (product == null || !product.trackInventory) continue;

          final origQty = (item['qty'] as num?)?.toDouble() ?? 0;
          final restoreQty = isPartial
              ? (effectiveRefundQtys[i] ?? 0)
              : origQty;
          if (restoreQty <= 0) continue;

          final unitId = item['productUnitId'] as String? ?? '';
          final unitName = item['unitName'] as String? ?? '';
          final unit = product.units.firstWhere(
            (u) => u.id == unitId || u.unitName == unitName,
            orElse: () => product.defaultUnit,
          );
          final restoreBaseQty = restoreQty * unit.conversionToBase;
          if (restoreBaseQty <= 0) continue;

          final nextBalance =
              (runningBalance[product.id] ?? product.stockOnHand) +
              restoreBaseQty;
          runningBalance[product.id] = nextBalance;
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
              now.toIso8601String(),
            ],
          );
        }
      }

      if (isPartial) {
        final refundedRawItems = <Map<String, dynamic>>[];
        final remainingRawItems = <Map<String, dynamic>>[];
        var rfSubtotal = 0;
        var rfDiscounts = 0;
        var remSubtotal = 0;
        var remDiscounts = 0;

        for (var i = 0; i < rawItems.length; i++) {
          final item = rawItems[i];
          final origQty = (item['qty'] as num?)?.toDouble() ?? 0;
          final reqQty = (effectiveRefundQtys[i] ?? 0).clamp(0.0, origQty);
          final origLineTotal = (item['lineTotal'] as num?)?.toInt() ?? 0;
          final origDiscount = (item['discountAmount'] as num?)?.toInt() ?? 0;
          final origCostTotal = (item['costTotal'] as num?)?.toInt() ?? 0;

          var rfLineTotal = 0;
          var rfDiscount = 0;
          var rfCost = 0;
          if (reqQty > 0 && origQty > 0) {
            final ratio = reqQty / origQty;
            rfLineTotal = (origLineTotal * ratio).round();
            rfDiscount = (origDiscount * ratio).round();
            rfCost = (origCostTotal * ratio).round();
            rfSubtotal += rfLineTotal + rfDiscount;
            rfDiscounts += rfDiscount;
            refundedRawItems.add({
              ...item,
              'qty': reqQty,
              'discountAmount': rfDiscount,
              'lineTotal': rfLineTotal,
              'costTotal': rfCost,
            });
          }
          final remQty = origQty - reqQty;
          if (remQty > 1e-6) {
            final remLineTotal = (origLineTotal - rfLineTotal).clamp(
              0,
              origLineTotal,
            );
            final remDiscount = (origDiscount - rfDiscount).clamp(
              0,
              origDiscount,
            );
            final remCost = (origCostTotal - rfCost).clamp(0, origCostTotal);
            remSubtotal += remLineTotal + remDiscount;
            remDiscounts += remDiscount;
            remainingRawItems.add({
              ...item,
              'qty': remQty,
              'discountAmount': remDiscount,
              'lineTotal': remLineTotal,
              'costTotal': remCost,
            });
          }
        }

        final refundAmount = refundedRawItems
            .fold<int>(
              0,
              (sum, m) => sum + ((m['lineTotal'] as num?)?.toInt() ?? 0),
            )
            .clamp(0, receipt.totalAmount);
        final remainingTotal = (receipt.totalAmount - refundAmount).clamp(
          0,
          receipt.totalAmount,
        );

        // Allocate refundAmount across original payment methods.
        var toAllocate = refundAmount;
        final refundedPayments = <PaymentEntry>[];
        final remainingPayments = <PaymentEntry>[];
        for (final p in receipt.payments) {
          if (toAllocate <= 0) {
            remainingPayments.add(p);
            continue;
          }
          final take = p.amount <= toAllocate ? p.amount : toAllocate;
          toAllocate -= take;
          if (take > 0) {
            refundedPayments.add(
              PaymentEntry(
                method: p.method,
                amount: take,
                referenceNo: p.referenceNo,
              ),
            );
          }
          final left = p.amount - take;
          if (left > 0) {
            remainingPayments.add(
              PaymentEntry(
                method: p.method,
                amount: left,
                referenceNo: p.referenceNo,
              ),
            );
          }
        }
        if (refundedPayments.isEmpty && refundAmount > 0) {
          refundedPayments.add(
            PaymentEntry(method: PaymentMethod.cash, amount: refundAmount),
          );
        }

        final remPaymentsJson = jsonEncode(
          remainingPayments
              .map(
                (p) => {
                  'method': p.method.apiValue,
                  'amount': p.amount,
                  'referenceNo': p.referenceNo,
                },
              )
              .toList(),
        );
        final rfPaymentsJson = jsonEncode(
          refundedPayments
              .map(
                (p) => {
                  'method': p.method.apiValue,
                  'amount': p.amount,
                  'referenceNo': p.referenceNo,
                },
              )
              .toList(),
        );

        // Update original completed sale to reflect only the remaining items.
        await _db.customStatement(
          '''
          UPDATE sales
          SET subtotal = ?, item_discounts_total = ?, total_amount = ?,
              paid_amount = ?, change_amount = 0, items_json = ?, payments_json = ?
          WHERE id = ?
          ''',
          [
            remSubtotal,
            remDiscounts,
            remainingTotal,
            remainingTotal,
            jsonEncode(remainingRawItems),
            remPaymentsJson,
            receiptId,
          ],
        );

        // Generate a unique partial refund invoice number (e.g. INV-001-RF).
        final existingRf = await _db
            .customSelect(
              'SELECT COUNT(*) AS c FROM sales WHERE invoice_number LIKE ?',
              variables: [Variable.withString('${receipt.invoiceNumber}-RF%')],
            )
            .getSingle();
        final rfSeq = existingRf.read<int>('c');
        final rfInvoiceNumber = rfSeq == 0
            ? '${receipt.invoiceNumber}-RF'
            : '${receipt.invoiceNumber}-RF${rfSeq + 1}';
        final rfId = 'rf-${UuidGenerator.v7()}';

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
            rfId,
            rfInvoiceNumber,
            UuidGenerator.v7(),
            row.read<String>('branch_id'),
            row.read<String>('branch_name'),
            row.read<String>('branch_code'),
            row.read<String>('shop_name'),
            approver.fullName,
            row.readNullable<String>('customer_id'),
            row.readNullable<String>('customer_name'),
            row.read<String>('price_list_id'),
            row.read<String>('price_tier'),
            rfSubtotal,
            rfDiscounts,
            0,
            0,
            refundAmount,
            refundAmount,
            0,
            jsonEncode(refundedRawItems),
            rfPaymentsJson,
            SyncStatus.pending.apiValue,
            null,
            SaleStatus.refunded.apiValue,
            effectiveReason,
            now.toIso8601String(),
            approver.fullName,
            row.readNullable<String>('shift_id'),
            now.toIso8601String(),
          ],
        );

        await _insertAuditLogRow(
          AuditLogEntry(
            id: UuidGenerator.v7(),
            action: AuditActionType.saleRefunded,
            actorUserId: session.userId,
            actorName: session.fullName,
            actorRole: session.role,
            approvedByUserId: approver.userId,
            approvedByName: approver.fullName,
            approvedByRole: approver.role,
            targetId: rfInvoiceNumber,
            amountMmk: refundAmount,
            reason: effectiveReason,
            details: '$rfInvoiceNumber (တစ်စိတ်တစ်ပိုင်း ငွေပြန်အမ်း)',
            createdAt: now,
          ),
        );

        final saleCustomerId = row.readNullable<String>('customer_id');
        final rfCreditPortion = refundedPayments
            .where((p) => p.method == PaymentMethod.credit)
            .fold<int>(0, (sum, p) => sum + p.amount);
        if (rfCreditPortion > 0 && saleCustomerId != null) {
          await _applyCustomerCreditInTx(
            customerId: saleCustomerId,
            delta: -rfCreditPortion,
            type: CreditTransactionType.voidReversal,
            saleId: rfId,
            invoiceNumber: rfInvoiceNumber,
            note: effectiveReason,
            actorUserId: approver.userId,
            actorName: approver.fullName,
            createdAt: now,
          );
        }

        final rfRows = await _db
            .customSelect(
              'SELECT * FROM sales WHERE id = ? LIMIT 1',
              variables: [Variable.withString(rfId)],
            )
            .get();
        return _rowToSaleReceipt(rfRows.first);
      }

      await _db.customStatement(
        '''
        UPDATE sales
        SET status = ?, status_reason = ?, status_updated_at = ?, approved_by_name = ?
        WHERE id = ?
        ''',
        [
          targetStatus.apiValue,
          effectiveReason,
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
          reason: effectiveReason,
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
          note: effectiveReason,
          actorUserId: approver.userId,
          actorName: approver.fullName,
          createdAt: now,
        );
      }

      return receipt.copyWith(
        status: targetStatus,
        statusReason: effectiveReason,
        statusUpdatedAt: now,
        approvedByName: approver.fullName,
      );
    });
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
