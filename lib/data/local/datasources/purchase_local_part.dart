part of '../pos_local_datasource.dart';

mixin _PurchaseLocalMixin on _PosLocalDataSourceBase, _CatalogLocalMixin {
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
      paymentTermDays: r.data.containsKey('payment_term_days')
          ? _readMoney(r, 'payment_term_days')
          : 0,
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
          'SELECT * FROM suppliers ORDER BY created_at DESC, rowid DESC',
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
    int paymentTermDays = 0,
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
    final cleanTermDays = paymentTermDays < 0 ? 0 : paymentTermDays;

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
          SET name = ?, phone = ?, address = ?, note = ?, payment_term_days = ?
          WHERE id = ?
          ''',
          [cleanName, cleanPhone, cleanAddress, cleanNote, cleanTermDays, id],
        );
        return current.copyWith(
          name: cleanName,
          phone: cleanPhone,
          address: cleanAddress,
          note: cleanNote,
          paymentTermDays: cleanTermDays,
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
        paymentTermDays: cleanTermDays,
        createdAt: now,
      );
      await _db.customStatement(
        '''
        INSERT INTO suppliers (
          id, name, phone, address, note, payable_balance, payment_term_days, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          supplier.id,
          supplier.name,
          supplier.phone,
          supplier.address,
          supplier.note,
          0,
          cleanTermDays,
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
                'SELECT * FROM purchase_orders WHERE supplier_id = ? ORDER BY created_at DESC, rowid DESC',
                variables: [Variable.withString(supplierId)],
              )
              .get()
        : await _db
              .customSelect(
                'SELECT * FROM purchase_orders ORDER BY created_at DESC, rowid DESC',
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
    bool deductFromCashDrawer = true,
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
        items: [
          for (var i = 0; i < poItems.length; i++)
            ReceivePurchaseItemInput(
              purchaseOrderItemId: poItems[i].id,
              receiveQty: poItems[i].orderedQty,
              expiryDate: i < items.length ? items[i].expiryDate : null,
            ),
        ],
        paidNow: paidNow,
        paymentMethod: paymentMethod,
        referenceNo: referenceNo,
        note: cleanNote,
        deductFromCashDrawer: deductFromCashDrawer,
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
    bool deductFromCashDrawer = true,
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
        deductFromCashDrawer: deductFromCashDrawer,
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
    bool deductFromCashDrawer = true,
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

      if (recvInput.expiryDate != null) {
        await _insertStockBatchInTx(
          productId: product.id,
          sku: product.sku,
          productName: product.name,
          baseUnitName: product.baseUnitName,
          expiryDate: recvInput.expiryDate!,
          qtyBase: receivedBaseQty,
          sourceType: 'PO_RECEIVE',
          sourceRef: po.poNumber,
          createdBy: session.fullName,
          createdAt: now,
        );
      }

      final expNoteSuffix = recvInput.expiryDate != null
          ? ' • EXP: ${_formatExpiryDateIso(recvInput.expiryDate!)}'
          : '';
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
          '${po.poNumber} • ${po.supplierName} • အရင်း ${product.costPrice}→$newWeightedCost ကျပ်$expNoteSuffix',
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
        deductFromCashDrawer: deductFromCashDrawer,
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
    bool deductFromCashDrawer = true,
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
        deductFromCashDrawer: deductFromCashDrawer,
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
    bool deductFromCashDrawer = true,
  }) async {
    if (!deductFromCashDrawer ||
        paymentMethod != PaymentMethod.cash ||
        amount <= 0) {
      return;
    }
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
                'SELECT * FROM supplier_ledger WHERE supplier_id = ? ORDER BY created_at DESC, rowid DESC LIMIT ?',
                variables: [
                  Variable.withString(supplierId),
                  Variable.withInt(limit),
                ],
              )
              .get()
        : await _db
              .customSelect(
                'SELECT * FROM supplier_ledger ORDER BY created_at DESC, rowid DESC LIMIT ?',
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
