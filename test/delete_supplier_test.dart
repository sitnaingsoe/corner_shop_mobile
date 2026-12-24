import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/entities/purchase_entities.dart';
import 'package:corner_shop_mobile/domain/errors/pos_failure.dart';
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
  test('Only Owner can delete a supplier without payable balance or open PO', () async {
    final container = ProviderContainer(overrides: [...testOverrides()]);
    addTearDown(container.dispose);

    // 1. Login as Cashier -> denied
    expect(
      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'cashier@cornershop.local', password: 'Cashier@12345'),
      isTrue,
    );
    final cashierSession = container.read(authNotifierProvider).session!;
    final ds = container.read(posLocalDataSourceProvider);

    expect(
      () => ds.deleteLocalSupplier(
        session: cashierSession,
        supplierId: 'sup-shweman',
      ),
      throwsA(
        isA<PosException>().having((e) => e.code, 'code', 'FORBIDDEN'),
      ),
    );
    expect(
      await container
          .read(purchaseNotifierProvider.notifier)
          .deleteSupplier('sup-shweman'),
      isNotNull,
    );

    // 2. Login as Owner
    expect(
      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
      isTrue,
    );
    final ownerSession = container.read(authNotifierProvider).session!;

    final supplier = await ds.saveLocalSupplier(
      session: ownerSession,
      name: 'Temp Supplier',
      phone: '09123456789',
    );
    final product = container.read(catalogNotifierProvider).products.first;

    // Open PO blocks deletion
    final po = await ds.createLocalPurchaseOrder(
      session: ownerSession,
      supplierId: supplier.id,
      items: [
        CreatePurchaseOrderItemInput(
          productId: product.id,
          unitId: product.defaultUnit.id,
          qty: 2,
          unitCost: 1000,
        ),
      ],
    );
    expect(
      () => ds.deleteLocalSupplier(
        session: ownerSession,
        supplierId: supplier.id,
      ),
      throwsA(
        isA<PosException>().having(
          (e) => e.code,
          'code',
          'SUPPLIER_HAS_OPEN_PO',
        ),
      ),
    );

    // Cancel PO -> now safe to delete
    await ds.cancelLocalPurchaseOrder(
      session: ownerSession,
      purchaseOrderId: po.id,
    );

    final err = await container
        .read(purchaseNotifierProvider.notifier)
        .deleteSupplier(supplier.id);
    expect(err, isNull);
    expect(
      container.read(purchaseNotifierProvider).suppliers.map((s) => s.id),
      isNot(contains(supplier.id)),
    );

    final logs = await ds.getAuditLogs(limit: 10);
    expect(
      logs.any((l) => l.action == AuditActionType.supplierDeleted),
      isTrue,
    );
  });

  testWidgets('SuppliersSection shows Delete button for Owner and deletes after confirm', (tester) async {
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

    final ownerSession = container.read(authNotifierProvider).session!;
    final ds = container.read(posLocalDataSourceProvider);
    final deletable = await ds.saveLocalSupplier(
      session: ownerSession,
      name: 'Alpha Wholesale',
      phone: '09420123456',
    );
    await container.read(purchaseNotifierProvider.notifier).refreshPurchases();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: SuppliersSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final deleteBtn = find.byKey(Key('delete_supplier_${deletable.id}'));
    await tester.ensureVisible(deleteBtn);
    await tester.pumpAndSettle();
    expect(deleteBtn, findsOneWidget);

    await tester.tap(deleteBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm_delete_supplier_dialog')), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm_delete_supplier_button')));
    await tester.pumpAndSettle();

    expect(find.text('Alpha Wholesale'), findsNothing);
    expect(
      container.read(purchaseNotifierProvider).suppliers.map((s) => s.id),
      isNot(contains(deletable.id)),
    );
  });
}
