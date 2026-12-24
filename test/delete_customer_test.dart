import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/errors/pos_failure.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/credit_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/widgets/credit_ledger_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test('Only Owner can delete a customer without debt; walk-in and indebted customers are protected', () async {
    final container = ProviderContainer(overrides: [...testOverrides()]);
    addTearDown(container.dispose);

    // 1. Login as Cashier -> cannot delete
    expect(
      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'cashier@cornershop.local', password: 'Cashier@12345'),
      isTrue,
    );
    final cashierSession = container.read(authNotifierProvider).session!;
    final ds = container.read(posLocalDataSourceProvider);

    final created = await ds.createLocalCustomer(
      name: 'U Ba',
      phone: '09123456789',
      creditLimit: 50000,
    );

    expect(
      () => ds.deleteLocalCustomer(
        session: cashierSession,
        customerId: created.id,
      ),
      throwsA(
        isA<PosException>().having((e) => e.code, 'code', 'FORBIDDEN'),
      ),
    );
    expect(
      await container
          .read(creditNotifierProvider.notifier)
          .deleteCustomer(created.id),
      isFalse,
    );

    // 2. Login as Owner
    expect(
      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
      isTrue,
    );
    final ownerSession = container.read(authNotifierProvider).session!;

    // Walk-in protected
    expect(
      () => ds.deleteLocalCustomer(
        session: ownerSession,
        customerId: 'cust-walkin',
      ),
      throwsA(
        isA<PosException>().having((e) => e.code, 'code', 'WALKIN_PROTECTED'),
      ),
    );

    // Indebted customer (cust-komin has 5000 debt in demo seed) protected
    expect(
      () => ds.deleteLocalCustomer(
        session: ownerSession,
        customerId: 'cust-komin',
      ),
      throwsA(
        isA<PosException>().having((e) => e.code, 'code', 'CUSTOMER_HAS_DEBT'),
      ),
    );

    // Zero-balance customer deleted cleanly + audit log written
    expect(
      await container
          .read(creditNotifierProvider.notifier)
          .deleteCustomer(created.id),
      isTrue,
    );

    final remainingIds =
        container.read(creditNotifierProvider).customers.map((c) => c.id);
    expect(remainingIds, isNot(contains(created.id)));
    expect(
      container.read(catalogNotifierProvider).customers.map((c) => c.id),
      isNot(contains(created.id)),
    );

    final logs = await ds.getAuditLogs(limit: 10);
    expect(logs.any((l) => l.action == AuditActionType.customerDeleted), isTrue);
  });

  testWidgets('CreditLedgerPage shows Delete button only for Owner and deletes after confirm', (tester) async {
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

    final ds = container.read(posLocalDataSourceProvider);
    final deletable = await ds.createLocalCustomer(
      name: 'Daw Mya',
      phone: '09987654321',
      creditLimit: 20000,
    );
    await container.read(creditNotifierProvider.notifier).refreshCreditState();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: CreditLedgerPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Owner sees delete button for Daw Mya, NOT for Walk-in Customer
    final deleteBtn = find.byKey(Key('delete_customer_${deletable.id}'));
    await tester.ensureVisible(deleteBtn);
    await tester.pumpAndSettle();
    expect(deleteBtn, findsOneWidget);
    expect(find.byKey(const Key('delete_customer_cust-walkin')), findsNothing);

    await tester.tap(deleteBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm_delete_customer_dialog')), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm_delete_customer_button')));
    await tester.pumpAndSettle();

    expect(find.text('Daw Mya'), findsNothing);
    expect(
      container.read(creditNotifierProvider).customers.map((c) => c.id),
      isNot(contains(deletable.id)),
    );
  });
}
