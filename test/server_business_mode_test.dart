import 'package:corner_shop_mobile/domain/entities/account_entities.dart';
import 'package:corner_shop_mobile/domain/entities/shop_entities.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/cart_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/screens/sales_history_screen.dart';
import 'package:corner_shop_mobile/presentation/widgets/cart_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test(
    'ShopLicense parses server businessType & feature flags and stays backward-compatible',
    () {
      // Backward-compatible legacy JSON without businessType / features
      final legacy = ShopLicense.fromJson({
        'id': 'lic-1',
        'tenantId': 't-1',
        'planName': 'Basic',
        'status': 'ACTIVE',
      });
      expect(legacy.businessType, StoreBusinessType.general);
      expect(legacy.effectiveFeatures.warranty, isFalse);
      expect(legacy.effectiveFeatures.decimalQty, isFalse);

      // Server-assigned Electrical Equipment Store with custom feature override
      final electrical = ShopLicense.fromJson({
        'id': 'lic-2',
        'tenantId': 't-2',
        'planName': 'Electrical Pro',
        'status': 'ACTIVE',
        'businessType': 'ELECTRICAL',
        'features': {'warranty': true, 'decimalQty': true, 'quotation': true},
      });
      expect(electrical.businessType, StoreBusinessType.electrical);
      expect(electrical.effectiveFeatures.warranty, isTrue);
      expect(electrical.effectiveFeatures.decimalQty, isTrue);
      expect(electrical.effectiveFeatures.quotation, isTrue);
      expect(
        electrical.businessType.unitPresets,
        containsAll(['မီတာ (m)', 'ခွေ (Roll)']),
      );
      expect(
        electrical.businessType.thirdAttributeLabel(),
        'Spec (Watt/Amp)',
      );

      // Round-trip serialization preserves businessType & features offline
      final restored = ShopLicense.fromJson(electrical.toJson());
      expect(restored.businessType, StoreBusinessType.electrical);
      expect(restored.effectiveFeatures.decimalQty, isTrue);

      // Cabinet store defaults
      final cabinet = ShopLicense.fromJson({
        'id': 'lic-3',
        'tenantId': 't-3',
        'planName': 'Cabinet Pro',
        'status': 'ACTIVE',
        'businessType': 'CABINET',
      });
      expect(cabinet.businessType, StoreBusinessType.cabinet);
      expect(cabinet.effectiveFeatures.dimensions, isTrue);
      expect(cabinet.effectiveFeatures.depositDelivery, isTrue);
      expect(cabinet.effectiveFeatures.quotation, isTrue);
      expect(cabinet.businessType.unitPresets, contains('လုံး'));
    },
  );

  test(
    'Product brand, warrantyMonths, and dimensions persist in SQLite',
    () async {
      final container = ProviderContainer(overrides: [...testOverrides()]);
      addTearDown(container.dispose);

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
        isTrue,
      );
      final ds = container.read(posLocalDataSourceProvider);

      await ds.createLocalProduct(
        const CreateProductInput(
          sku: 'CAB-TEAK-01',
          name: '4-Door Teak Wardrobe',
          baseUnitName: 'လုံး',
          retailPrice: 450000,
          costPrice: 320000,
          initialStock: 3,
          brand: 'Myanmar Teak Craft',
          warrantyMonths: 24,
          dimensions: '6x7x2 ft',
        ),
      );

      final products = await ds.getProducts();
      final created = products.firstWhere((p) => p.sku == 'CAB-TEAK-01');
      expect(created.brand, 'Myanmar Teak Craft');
      expect(created.warrantyMonths, 24);
      expect(created.dimensions, '6x7x2 ft');
    },
  );

  testWidgets(
    'Electrical mode enables decimal qty input and Quotation copy in CartPanel, and SalesHistory has search bar',
    (tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          ...testOverrides(),
          shopBusinessConfigProvider.overrideWithValue((
            businessType: StoreBusinessType.electrical,
            features: ShopFeatureFlags.defaultsFor(
              StoreBusinessType.electrical,
            ),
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

      final product = container.read(catalogNotifierProvider).products.first;
      container.read(cartNotifierProvider.notifier).addProductToCart(product);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Row(
                children: [
                  Expanded(
                    child: CartPanel(onChargePressed: () {}),
                  ),
                  const Expanded(child: SalesHistoryView()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Quotation button visible for Electrical mode
      expect(find.byKey(const Key('cart_quotation_button')), findsOneWidget);

      // Tap qty -> enter decimal 2.5
      await tester.tap(find.byKey(Key('cart_line_qty_${product.sku}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart_qty_input_dialog')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('cart_qty_input_field')),
        '2.5',
      );
      await tester.tap(find.byKey(const Key('cart_qty_input_confirm')));
      await tester.pumpAndSettle();
      expect(container.read(cartNotifierProvider).cart.first.qty, 2.5);

      // Sales History search field and unified filter dropdown present
      expect(
        find.byKey(const Key('sales_history_search_field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('sales_history_filter_dropdown')),
        findsOneWidget,
      );
    },
  );
}
