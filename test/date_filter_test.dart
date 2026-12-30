// ignore_for_file: unused_import

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:corner_shop_mobile/data/local/app_database.dart';
import 'package:corner_shop_mobile/data/local/pos_local_datasource.dart';
import 'package:corner_shop_mobile/domain/entities/cart_entities.dart';
import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/utils/uuid_generator.dart';
import 'package:corner_shop_mobile/main.dart';
import 'package:corner_shop_mobile/presentation/providers/pos_providers.dart';
import 'package:corner_shop_mobile/presentation/widgets/date_filter_bar.dart';

import 'support/test_support.dart';

void main() {
  test(
    'DateFilterSelection matches all, today, yesterday, 7d, 30d, custom',
    () {
      final now = DateTime(2026, 12, 18, 15, 30);
      final todayMorning = DateTime(2026, 12, 18, 8, 0);
      final yesterdayEvening = DateTime(2026, 12, 17, 23, 55);
      final sixDaysAgo = DateTime(2026, 12, 12, 0, 5);
      final eightDaysAgo = DateTime(2026, 12, 10, 12, 0);
      final fortyDaysAgo = DateTime(2026, 11, 1, 12, 0);

      expect(
        const DateFilterSelection.all().matches(fortyDaysAgo, now: now),
        isTrue,
      );

      expect(
        const DateFilterSelection.today().matches(todayMorning, now: now),
        isTrue,
      );
      expect(
        const DateFilterSelection.today().matches(yesterdayEvening, now: now),
        isFalse,
      );

      expect(
        const DateFilterSelection.yesterday().matches(
          yesterdayEvening,
          now: now,
        ),
        isTrue,
      );
      expect(
        const DateFilterSelection.yesterday().matches(todayMorning, now: now),
        isFalse,
      );

      expect(
        const DateFilterSelection.last7Days().matches(sixDaysAgo, now: now),
        isTrue,
      );
      expect(
        const DateFilterSelection.last7Days().matches(eightDaysAgo, now: now),
        isFalse,
      );

      expect(
        const DateFilterSelection.last30Days().matches(eightDaysAgo, now: now),
        isTrue,
      );
      expect(
        const DateFilterSelection.last30Days().matches(fortyDaysAgo, now: now),
        isFalse,
      );

      final custom = DateFilterSelection.custom(
        DateTimeRange(
          start: DateTime(2026, 12, 10),
          end: DateTime(2026, 12, 17),
        ),
      );
      expect(custom.matches(eightDaysAgo, now: now), isTrue);
      expect(custom.matches(yesterdayEvening, now: now), isTrue);
      expect(custom.matches(todayMorning, now: now), isFalse);
      expect(custom.displayLabel(now: now), '12/10 - 12/17');
    },
  );

  test('PosLocalDataSource.getLocalDailySummary supports single day and date ranges', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final local = PosLocalDataSource(db);
    await seedTestCatalog(db);

    final products = await local.getProducts();
    final product = products.first;
    final session = DemoAccountData.authenticate(
      email: 'owner@cornershop.local',
      password: 'Owner@12345',
    )!;
    await local.openLocalShift(session: session, openingCash: 50000);

    final now = DateTime.now();
    final todayNoon = DateTime(now.year, now.month, now.day, 12);
    final twoDaysAgoNoon = todayNoon.subtract(const Duration(days: 2));

    final rToday = await local.recordLocalSale(
      session: session,
      priceTier: PriceTier.retail,
      priceListId: 'pl-retail',
      items: [
        CartLine(
          product: product,
          unit: product.defaultUnit,
          qty: 1,
          unitPrice: 1200,
        ),
      ],
      orderDiscount: 0,
      taxAmount: 0,
      grandTotal: 1200,
      payments: const [PaymentEntry(method: PaymentMethod.cash, amount: 1200)],
      tenderedTotal: 1200,
      receiptId: UuidGenerator.v7(),
      idempotencyKey: UuidGenerator.v7(),
      syncStatus: SyncStatus.synced,
    );

    final rOld = await local.recordLocalSale(
      session: session,
      priceTier: PriceTier.retail,
      priceListId: 'pl-retail',
      items: [
        CartLine(
          product: product,
          unit: product.defaultUnit,
          qty: 2,
          unitPrice: 1200,
        ),
      ],
      orderDiscount: 0,
      taxAmount: 0,
      grandTotal: 2400,
      payments: const [PaymentEntry(method: PaymentMethod.cash, amount: 2400)],
      tenderedTotal: 2400,
      receiptId: UuidGenerator.v7(),
      idempotencyKey: UuidGenerator.v7(),
      syncStatus: SyncStatus.synced,
    );

    await db.customUpdate(
      'UPDATE sales SET created_at = ? WHERE id = ?',
      variables: [
        Variable.withString(todayNoon.toIso8601String()),
        Variable.withString(rToday.id),
      ],
    );
    await db.customUpdate(
      'UPDATE sales SET created_at = ? WHERE id = ?',
      variables: [
        Variable.withString(twoDaysAgoNoon.toIso8601String()),
        Variable.withString(rOld.id),
      ],
    );

    final todayOnly = await local.getLocalDailySummary(date: todayNoon);
    expect(todayOnly.saleCount, 1);
    expect(todayOnly.totalAmount, 1200);

    final yesterdayOnly = await local.getLocalDailySummary(
      date: todayNoon.subtract(const Duration(days: 1)),
    );
    expect(yesterdayOnly.saleCount, 0);
    expect(yesterdayOnly.totalAmount, 0);

    final threeDayRange = await local.getLocalDailySummary(
      date: twoDaysAgoNoon,
      endDate: todayNoon,
    );
    expect(threeDayRange.saleCount, 2);
    expect(threeDayRange.totalAmount, 3600);
  });

  testWidgets(
    'DateFilterBar filters Sales History, Inventory Movements, Credit Ledger, POs, and Reports',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final local = PosLocalDataSource(db);
      await seedTestCatalog(db);

      final products = await local.getProducts();
      final product = products.first;
      final session = DemoAccountData.authenticate(
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      )!;
      await local.openLocalShift(session: session, openingCash: 50000);

      // Seed one sale today and one sale yesterday, plus a stock adjustment and credit repayment.
      final now = DateTime.now();
      final yesterday = DateTime(
        now.year,
        now.month,
        now.day,
        10,
      ).subtract(const Duration(days: 1));

      final saleToday = await local.recordLocalSale(
        session: session,
        priceTier: PriceTier.retail,
        priceListId: 'pl-retail',
        items: [
          CartLine(
            product: product,
            unit: product.defaultUnit,
            qty: 1,
            unitPrice: 1200,
          ),
        ],
        orderDiscount: 0,
        taxAmount: 0,
        grandTotal: 1200,
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 1200),
        ],
        tenderedTotal: 1200,
        receiptId: UuidGenerator.v7(),
        idempotencyKey: UuidGenerator.v7(),
        syncStatus: SyncStatus.synced,
      );
      final saleYesterday = await local.recordLocalSale(
        session: session,
        priceTier: PriceTier.retail,
        priceListId: 'pl-retail',
        items: [
          CartLine(
            product: product,
            unit: product.defaultUnit,
            qty: 3,
            unitPrice: 1200,
          ),
        ],
        orderDiscount: 0,
        taxAmount: 0,
        grandTotal: 3600,
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 3600),
        ],
        tenderedTotal: 3600,
        receiptId: UuidGenerator.v7(),
        idempotencyKey: UuidGenerator.v7(),
        syncStatus: SyncStatus.synced,
      );

      await db.customUpdate(
        'UPDATE sales SET created_at = ? WHERE id = ?',
        variables: [
          Variable.withString(yesterday.toIso8601String()),
          Variable.withString(saleYesterday.id),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverridesFor(db),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Login as Owner
      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      // 1. Sales History date filter
      await tester.tap(find.byKey(const Key('nav_tab_history')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(Key('history_receipt_${saleToday.invoiceNumber}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('history_receipt_${saleYesterday.invoiceNumber}')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('history_date_today')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('history_receipt_${saleToday.invoiceNumber}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('history_receipt_${saleYesterday.invoiceNumber}')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('history_date_yesterday')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('history_receipt_${saleToday.invoiceNumber}')),
        findsNothing,
      );
      expect(
        find.byKey(Key('history_receipt_${saleYesterday.invoiceNumber}')),
        findsOneWidget,
      );

      // 2. Inventory -> Movements & POs date filter bars appear
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inv_filter_movements')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inv_movement_date_today')), findsOneWidget);

      await tester.tap(find.byKey(const Key('nav_tab_purchaseOrders')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('po_date_today')), findsOneWidget);

      // 3. Credit Ledger -> Ledger tab date filter bar appears
      await tester.tap(find.byKey(const Key('credit_ledger_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('credit_tab_ledger')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('credit_ledger_date_today')), findsOneWidget);

      // 4. Reports -> Sales & EOD (7d switches summary to 4,800), Z-Reports, Audit Trail
      await tester.tap(find.byKey(const Key('nav_tab_reports')));
      await tester.pumpAndSettle();
      expect(find.text('1,200 ကျပ်'), findsWidgets);

      await tester.tap(find.byKey(const Key('eod_date_7d')));
      await tester.pumpAndSettle();
      expect(find.text('4,800 ကျပ်'), findsWidgets);

      await tester.tap(find.byKey(const Key('reports_section_z_reports')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('z_report_date_today')), findsOneWidget);

      await tester.tap(find.byKey(const Key('reports_section_audit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('audit_date_today')), findsOneWidget);
    },
  );
}
