import 'package:corner_shop_mobile/domain/entities/purchase_entities.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/providers/purchase_provider.dart';
import 'package:corner_shop_mobile/presentation/widgets/purchase_management_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test(
    'Supplier paymentTermDays persists and computes overdue & AP aging buckets',
    () async {
      final container = ProviderContainer(overrides: [...testOverrides()]);
      addTearDown(container.dispose);

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
        isTrue,
      );
      final session = container.read(authNotifierProvider).session!;
      final ds = container.read(posLocalDataSourceProvider);
      final db = container.read(appDatabaseProvider);
      final product = container.read(catalogNotifierProvider).products.first;

      final supplier = await ds.saveLocalSupplier(
        session: session,
        name: 'Credit Term Distributor',
        phone: '09777123456',
        paymentTermDays: 7,
      );
      expect(supplier.paymentTermDays, 7);

      final po = await ds.createLocalPurchaseOrder(
        session: session,
        supplierId: supplier.id,
        items: [
          CreatePurchaseOrderItemInput(
            productId: product.id,
            unitId: product.defaultUnit.id,
            qty: 5,
            unitCost: 2000,
          ),
        ],
        receiveImmediately: true,
        paidNow: 0,
      );
      expect(po.balanceDue, 10000);

      // Backdate PO received_at by 12 days so it is 5 days overdue (term = 7d).
      final twelveDaysAgo = DateTime.now()
          .subtract(const Duration(days: 12))
          .toIso8601String();
      await db.customStatement(
        'UPDATE purchase_orders SET created_at = ?, received_at = ? WHERE id = ?',
        [twelveDaysAgo, twelveDaysAgo, po.id],
      );

      await container
          .read(purchaseNotifierProvider.notifier)
          .refreshPurchases();
      final state = container.read(purchaseNotifierProvider);
      final loadedSupplier = state.suppliers.firstWhere(
        (s) => s.id == supplier.id,
      );
      expect(loadedSupplier.paymentTermDays, 7);
      expect(state.maxOverdueDaysForSupplier(loadedSupplier), 5);
      expect(state.overdueAmountForSupplier(loadedSupplier), 10000);
      expect(state.overdueSupplierCount, greaterThanOrEqualTo(1));
      expect(state.apAgingBuckets.days8To30, greaterThanOrEqualTo(10000));
    },
  );

  testWidgets(
    'AP screen shows Payables Due + Aging bar, Supplier Detail Sheet, and Payment PO selector with overpayment guard',
    (tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(overrides: [...testOverrides()]);
      addTearDown(container.dispose);

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
        isTrue,
      );
      final session = container.read(authNotifierProvider).session!;
      final ds = container.read(posLocalDataSourceProvider);
      final product = container.read(catalogNotifierProvider).products.first;

      final supplier = await ds.saveLocalSupplier(
        session: session,
        name: 'Yangon Beverage Supply',
        phone: '09955112233',
        paymentTermDays: 14,
      );
      await ds.createLocalPurchaseOrder(
        session: session,
        supplierId: supplier.id,
        items: [
          CreatePurchaseOrderItemInput(
            productId: product.id,
            unitId: product.defaultUnit.id,
            qty: 3,
            unitCost: 5000,
          ),
        ],
        receiveImmediately: true,
        paidNow: 0,
      );
      await container
          .read(purchaseNotifierProvider.notifier)
          .refreshPurchases();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SuppliersSection(
                mode: SuppliersSectionMode.accountsPayableOnly,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // AP screen shows AP aging bar and the indebted supplier directly with Pay action
      expect(find.byKey(const Key('ap_aging_bar')), findsOneWidget);
      expect(find.byKey(Key('supplier_card_${supplier.id}')), findsOneWidget);
      expect(find.byKey(Key('pay_supplier_${supplier.id}')), findsOneWidget);

      // Tap supplier card -> opens SupplierDetailDialog
      await tester.tap(find.byKey(Key('supplier_card_${supplier.id}')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('supplier_detail_dialog_${supplier.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('supplier_detail_copy_statement_button')),
        findsOneWidget,
      );

      // Tap Pay AP button inside detail dialog -> opens RecordSupplierPaymentDialog
      await tester.tap(find.byKey(const Key('supplier_detail_pay_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('supplier_payment_po_dropdown')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('supplier_payment_cash_drawer_info')),
        findsOneWidget,
      );

      // Overpayment disables confirm button
      await tester.enterText(
        find.byKey(const Key('supplier_payment_amount_field')),
        '999999',
      );
      await tester.pump();
      final confirmBtn = tester.widget<FilledButton>(
        find.byKey(const Key('confirm_supplier_payment_button')),
      );
      expect(confirmBtn.onPressed, isNull);
    },
  );
}
