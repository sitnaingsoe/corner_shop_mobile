import 'package:corner_shop_mobile/domain/entities/account_entities.dart';
import 'package:corner_shop_mobile/domain/entities/shop_entities.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/screens/inventory_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test(
    'Units are scoped by shop type, custom units persist, in-use units are protected, and categories can be deleted',
    () async {
      final container = ProviderContainer(overrides: [...testOverrides()]);
      addTearDown(container.dispose);

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
        isTrue,
      );

      final catalogNotifier = container.read(catalogNotifierProvider.notifier);

      // 1. Each shop type has its own unit presets
      final generalUnits = container
          .read(catalogNotifierProvider)
          .unitsFor(StoreBusinessType.general);
      final electricalUnits = container
          .read(catalogNotifierProvider)
          .unitsFor(StoreBusinessType.electrical);
      final cabinetUnits = container
          .read(catalogNotifierProvider)
          .unitsFor(StoreBusinessType.cabinet);

      expect(generalUnits, containsAll(['ခု', 'ထုပ်', 'ပုလင်း', 'ဖာ']));
      expect(electricalUnits, containsAll(['မီတာ (m)', 'ခွေ (Roll)', 'ချောင်း']));
      expect(electricalUnits, isNot(contains('ပုလင်း')));
      expect(cabinetUnits, containsAll(['လုံး', 'ချပ်', 'စုံ (Set)']));
      expect(cabinetUnits, isNot(contains('ထုပ်')));

      // 2. Adding a custom unit in Electrical does not leak into Cabinet
      final added = await catalogNotifier.createUnit(
        businessType: StoreBusinessType.electrical,
        name: 'Spool',
      );
      expect(added.error, isNull);
      expect(added.unitName, 'Spool');
      expect(
        container
            .read(catalogNotifierProvider)
            .unitsFor(StoreBusinessType.electrical),
        contains('Spool'),
      );
      expect(
        container
            .read(catalogNotifierProvider)
            .unitsFor(StoreBusinessType.cabinet),
        isNot(contains('Spool')),
      );

      // 3. Deleting an unused custom unit & preset unit works, and restore brings back preset
      expect(
        await catalogNotifier.deleteUnit(
          businessType: StoreBusinessType.electrical,
          name: 'Spool',
        ),
        isNull,
      );
      expect(
        container
            .read(catalogNotifierProvider)
            .unitsFor(StoreBusinessType.electrical),
        isNot(contains('Spool')),
      );

      expect(
        await catalogNotifier.deleteUnit(
          businessType: StoreBusinessType.electrical,
          name: 'ချောင်း',
        ),
        isNull,
      );
      expect(
        container
            .read(catalogNotifierProvider)
            .unitsFor(StoreBusinessType.electrical),
        isNot(contains('ချောင်း')),
      );

      expect(
        await catalogNotifier.restoreDefaultUnits(StoreBusinessType.electrical),
        isNull,
      );
      expect(
        container
            .read(catalogNotifierProvider)
            .unitsFor(StoreBusinessType.electrical),
        contains('ချောင်း'),
      );

      // 4. Unit currently used by an active product cannot be deleted
      final ds = container.read(posLocalDataSourceProvider);
      await ds.createLocalProduct(
        const CreateProductInput(
          sku: 'ELEC-CABLE-01',
          name: 'Copper Cable 2.5mm',
          baseUnitName: 'မီတာ (m)',
          retailPrice: 1200,
          initialStock: 50,
        ),
      );
      final inUseErr = await catalogNotifier.deleteUnit(
        businessType: StoreBusinessType.electrical,
        name: 'မီတာ (m)',
      );
      expect(inUseErr, isNotNull);

      // 5. Creating and deleting a category unassigns products using it
      final catRes = await catalogNotifier.createCategory('Temp Cables');
      expect(catRes.error, isNull);
      final tempCat = catRes.category!;

      await ds.createLocalProduct(
        CreateProductInput(
          sku: 'ELEC-SW-01',
          name: 'Wall Switch',
          baseUnitName: 'ခု',
          retailPrice: 2500,
          categoryId: tempCat.id,
        ),
      );
      await catalogNotifier.refreshCatalog();
      expect(
        container
            .read(catalogNotifierProvider)
            .products
            .firstWhere((p) => p.sku == 'ELEC-SW-01')
            .categoryId,
        tempCat.id,
      );

      final delCatErr = await catalogNotifier.deleteCategory(tempCat.id);
      expect(delCatErr, isNull);
      expect(
        container
            .read(catalogNotifierProvider)
            .categories
            .any((c) => c.id == tempCat.id),
        isFalse,
      );
      expect(
        container
            .read(catalogNotifierProvider)
            .products
            .firstWhere((p) => p.sku == 'ELEC-SW-01')
            .categoryId,
        isNull,
      );
    },
  );

  testWidgets(
    'Units & Categories dialog shows shop-type units and allows deleting unit and category',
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

      final catRes = await container
          .read(catalogNotifierProvider.notifier)
          .createCategory('Lighting');
      expect(catRes.error, isNull);
      final lightingCat = catRes.category!;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: InventoryView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Units & Categories dialog
      await tester.tap(find.byKey(const Key('manage_units_categories_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('units_and_categories_dialog')),
        findsOneWidget,
      );
      // Shows Electrical shop units, not General-only units
      expect(find.byKey(const Key('unit_item_ခွေ (Roll)')), findsOneWidget);
      expect(find.byKey(const Key('unit_item_ပုလင်း')), findsNothing);

      // Delete unused electrical unit 'ခွေ (Roll)'
      await tester.tap(find.byKey(const Key('delete_unit_ခွေ (Roll)')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_unit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('unit_item_ခွေ (Roll)')), findsNothing);

      // Switch to Categories tab and delete 'Lighting'
      await tester.tap(find.byKey(const Key('manage_tab_categories')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(Key('category_item_${lightingCat.id}')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(Key('delete_category_${lightingCat.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_category_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(Key('category_item_${lightingCat.id}')),
        findsNothing,
      );
    },
  );
}
