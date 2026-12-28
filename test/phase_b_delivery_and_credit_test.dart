import 'package:corner_shop_mobile/domain/entities/account_entities.dart';
import 'package:corner_shop_mobile/domain/entities/cart_entities.dart';
import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/utils/uuid_generator.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/credit_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/providers/sales_provider.dart';
import 'package:corner_shop_mobile/presentation/widgets/checkout_dialog.dart';
import 'package:corner_shop_mobile/presentation/widgets/credit_ledger_dialog.dart';
import 'package:corner_shop_mobile/presentation/widgets/receipt_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test(
    'Sale delivery status, address, and date persist in SQLite and update cleanly',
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
      await ds.openLocalShift(session: session, openingCash: 50000);
      final product = container.read(catalogNotifierProvider).products.first;

      final receipt = await ds.recordLocalSale(
        session: session,
        priceTier: PriceTier.retail,
        priceListId: 'pl-retail',
        items: [
          CartLine(
            product: product,
            unit: product.defaultUnit,
            qty: 1,
            unitPrice: 100000,
          ),
        ],
        orderDiscount: 0,
        taxAmount: 0,
        grandTotal: 100000,
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 100000),
        ],
        tenderedTotal: 100000,
        receiptId: UuidGenerator.v7(),
        idempotencyKey: UuidGenerator.v7(),
        syncStatus: SyncStatus.synced,
      );

      final targetDate = DateTime(2027, 1, 10);
      final pending = await container
          .read(salesNotifierProvider.notifier)
          .updateSaleDelivery(
            saleId: receipt.id,
            deliveryStatus: DeliveryStatus.pending,
            deliveryAddress: 'No.12, Hledan St, Kamayut',
            deliveryDate: targetDate,
          );
      expect(pending, isNotNull);
      expect(pending!.deliveryStatus, DeliveryStatus.pending);
      expect(pending.deliveryAddress, 'No.12, Hledan St, Kamayut');
      expect(pending.isDeliveryPending, isTrue);

      final delivered = await container
          .read(salesNotifierProvider.notifier)
          .updateSaleDelivery(
            saleId: receipt.id,
            deliveryStatus: DeliveryStatus.delivered,
          );
      expect(delivered!.deliveryStatus, DeliveryStatus.delivered);
      expect(delivered.isDeliveryPending, isFalse);

      final history = await ds.getSalesHistory();
      final reloaded = history.firstWhere((r) => r.id == receipt.id);
      expect(reloaded.deliveryStatus, DeliveryStatus.delivered);
      expect(reloaded.deliveryAddress, 'No.12, Hledan St, Kamayut');
    },
  );

  testWidgets(
    'Cabinet mode shows Deposit/Delivery toggle in CheckoutDialog and delivery status switcher in ReceiptDialog',
    (tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          ...testOverrides(),
          shopBusinessConfigProvider.overrideWithValue((
            businessType: StoreBusinessType.cabinet,
            features: ShopFeatureFlags.defaultsFor(StoreBusinessType.cabinet),
          )),
        ],
      );
      addTearDown(container.dispose);

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
        isTrue,
      );
      final session = container.read(authNotifierProvider).session!;
      final ds = container.read(posLocalDataSourceProvider);
      await ds.openLocalShift(session: session, openingCash: 50000);
      final product = container.read(catalogNotifierProvider).products.first;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: CheckoutDialog(totalDue: 200000, isSubmitting: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Toggle Deposit/Delivery ON -> shows 30%/50% deposit chips & address field
      final toggle = find.byKey(const Key('checkout_delivery_toggle'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('checkout_deposit_30')), findsOneWidget);
      expect(find.byKey(const Key('checkout_deposit_50')), findsOneWidget);
      expect(
        find.byKey(const Key('checkout_delivery_address_field')),
        findsOneWidget,
      );

      // Verify ReceiptDialog shows Delivery status switcher
      final sale = await ds.recordLocalSale(
        session: session,
        priceTier: PriceTier.retail,
        priceListId: 'pl-retail',
        items: [
          CartLine(
            product: product,
            unit: product.defaultUnit,
            qty: 1,
            unitPrice: 200000,
          ),
        ],
        orderDiscount: 0,
        taxAmount: 0,
        grandTotal: 200000,
        payments: const [
          PaymentEntry(method: PaymentMethod.cash, amount: 200000),
        ],
        tenderedTotal: 200000,
        receiptId: UuidGenerator.v7(),
        idempotencyKey: UuidGenerator.v7(),
        syncStatus: SyncStatus.synced,
      );
      final withDelivery = (await container
          .read(salesNotifierProvider.notifier)
          .updateSaleDelivery(
            saleId: sale.id,
            deliveryStatus: DeliveryStatus.pending,
            deliveryAddress: 'Insein Rd, Yangon',
          ))!;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: ReceiptDialog(receipt: withDelivery)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('receipt_delivery_card')), findsOneWidget);
      expect(find.byKey(const Key('delivery_status_READY')), findsOneWidget);
    },
  );

  testWidgets(
    'Tapping customer card in CreditLedgerPage opens CustomerCreditDetailDialog with Copy Statement',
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
      final ds = container.read(posLocalDataSourceProvider);
      final customer = await ds.createLocalCustomer(
        name: 'U Ba Furniture Buyer',
        phone: '09444555666',
        creditLimit: 500000,
      );
      await container.read(creditNotifierProvider.notifier).refreshCreditState();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: CreditLedgerPage())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('credit_sort_toggle')), findsOneWidget);
      final card = find.byKey(Key('customer_credit_card_${customer.id}'));
      await tester.ensureVisible(card);
      await tester.tap(card);
      await tester.pumpAndSettle();

      expect(
        find.byKey(Key('customer_credit_detail_${customer.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('customer_copy_statement_button')),
        findsOneWidget,
      );
    },
  );
}
