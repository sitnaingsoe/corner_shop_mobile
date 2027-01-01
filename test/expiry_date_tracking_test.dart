import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/entities/purchase_entities.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/providers/inventory_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/purchase_provider.dart';
import 'package:corner_shop_mobile/presentation/widgets/expiry_alert_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test(
    'Stock-In and PO Receive record expiry batches, trigger alerts, and consume FEFO',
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
      final products = container.read(catalogNotifierProvider).products;
      final productA = products[0];
      final productB = products[1];

      final today = DateTime.now();
      final in5Days = DateTime(today.year, today.month, today.day)
          .add(const Duration(days: 5));
      final in20Days = DateTime(today.year, today.month, today.day)
          .add(const Duration(days: 20));
      final expired2DaysAgo = DateTime(today.year, today.month, today.day)
          .subtract(const Duration(days: 2));

      // 1. Stock-In productA with near-expiry (5 days)
      final stockInErr = await container
          .read(inventoryNotifierProvider.notifier)
          .adjustStock(
            productId: productA.id,
            movementType: StockAdjustmentType.purchaseReceive,
            qtyChange: 6,
            note: 'Batch A1',
            expiryDate: in5Days,
          );
      expect(stockInErr, isNull);

      var expiring = container.read(inventoryNotifierProvider).expiringItems;
      expect(expiring.length, 1);
      expect(expiring.first.productId, productA.id);
      expect(expiring.first.qtyRemaining, 6);
      expect(expiring.first.daysUntilExpiry(), 5);

      // Verify InventoryItem.nearestExpiryDate is populated
      final itemA = container
          .read(inventoryNotifierProvider)
          .inventorySnapshot!
          .items
          .firstWhere((i) => i.productId == productA.id);
      expect(itemA.nearestExpiryDate, isNotNull);

      // 2. PO Receive productB with already-expired batch and another 20-day batch
      final supplier = await ds.saveLocalSupplier(
        session: session,
        name: 'Expiry Test Supplier',
        phone: '09777000111',
      );
      final po = await ds.createLocalPurchaseOrder(
        session: session,
        supplierId: supplier.id,
        items: [
          CreatePurchaseOrderItemInput(
            productId: productB.id,
            unitId: productB.defaultUnit.id,
            qty: 10,
            unitCost: 1500,
          ),
        ],
      );

      final recvRes = await container
          .read(purchaseNotifierProvider.notifier)
          .receivePurchaseOrder(
            purchaseOrderId: po.id,
            items: [
              ReceivePurchaseItemInput(
                purchaseOrderItemId: po.items.first.id,
                receiveQty: 4,
                expiryDate: expired2DaysAgo,
              ),
            ],
            paidNow: 0,
            paymentMethod: PaymentMethod.cash,
          );
      expect(recvRes.error, isNull);

      final recvRes2 = await container
          .read(purchaseNotifierProvider.notifier)
          .receivePurchaseOrder(
            purchaseOrderId: po.id,
            items: [
              ReceivePurchaseItemInput(
                purchaseOrderItemId: po.items.first.id,
                receiveQty: 6,
                expiryDate: in20Days,
              ),
            ],
            paidNow: 0,
            paymentMethod: PaymentMethod.cash,
          );
      expect(recvRes2.error, isNull);

      expiring = container.read(inventoryNotifierProvider).expiringItems;
      expect(expiring.length, 3);
      // Earliest (expired) should be first
      expect(expiring.first.productId, productB.id);
      expect(expiring.first.isExpired(), isTrue);
      expect(expiring.first.sourceRef, po.poNumber);

      // 3. FEFO deduction: deducting 5 of productB clears the 4 expired units
      //    and reduces the 20-day batch from 6 to 5.
      final deductErr = await container
          .read(inventoryNotifierProvider.notifier)
          .adjustStock(
            productId: productB.id,
            movementType: StockAdjustmentType.damage,
            qtyChange: -5,
            note: 'Expired write-off',
          );
      expect(deductErr, isNull);

      expiring = container.read(inventoryNotifierProvider).expiringItems;
      expect(expiring.length, 2);
      final remainingB = expiring.firstWhere((e) => e.productId == productB.id);
      expect(remainingB.isExpired(), isFalse);
      expect(remainingB.qtyRemaining, 5);
    },
  );

  testWidgets('ExpiryAlertDialog shows expiring batches and supports window filter', (
    tester,
  ) async {
    final overrides = [...testOverrides()];
    late ProviderContainer container;

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const Scaffold(body: ExpiryAlertDialog());
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await container
        .read(authNotifierProvider.notifier)
        .login(email: 'owner@cornershop.local', password: 'Owner@12345');

    final product = container.read(catalogNotifierProvider).products.first;
    final today = DateTime.now();
    final in45Days = DateTime(today.year, today.month, today.day)
        .add(const Duration(days: 45));

    await container
        .read(inventoryNotifierProvider.notifier)
        .adjustStock(
          productId: product.id,
          movementType: StockAdjustmentType.purchaseReceive,
          qtyChange: 5,
          expiryDate: in45Days,
        );
    await tester.pumpAndSettle();

    // Default window is 30d, so 45-day batch is not shown yet
    expect(find.text(product.name), findsNothing);

    // Switch to 90d window
    await tester.tap(find.byKey(const Key('expiry_window_90d')));
    await tester.pumpAndSettle();

    expect(find.text(product.name), findsOneWidget);
  });
}
