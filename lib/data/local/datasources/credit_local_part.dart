part of '../pos_local_datasource.dart';

mixin _CreditLocalMixin on _PosLocalDataSourceBase {
  Future<List<Customer>> getCustomers() async {
    final rows = await _db.customSelect('SELECT * FROM customers ORDER BY rowid DESC').get();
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
                'SELECT * FROM credit_ledger WHERE customer_id = ? ORDER BY created_at DESC, rowid DESC LIMIT ?',
                variables: [
                  Variable.withString(customerId),
                  Variable.withInt(limit),
                ],
              )
              .get()
        : await _db
              .customSelect(
                'SELECT * FROM credit_ledger ORDER BY created_at DESC, rowid DESC LIMIT ?',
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
}
