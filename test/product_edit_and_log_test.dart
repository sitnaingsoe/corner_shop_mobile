import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/main.dart';
import 'package:corner_shop_mobile/presentation/providers/pos_providers.dart';

import 'support/test_support.dart';

void main() {
  testWidgets(
    'Edit product (Basic + Price tabs) updates catalog and records per-product log',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1150, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(overrides: testOverrides());
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      final loggedIn = await container
          .read(authNotifierProvider.notifier)
          .login(
            email: 'owner@cornershop.local',
            password: 'Owner@12345',
          );
      expect(loggedIn, isTrue);
      await tester.pumpAndSettle();

      // Open Inventory tab
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();

      // Record one stock adjustment so Movements tab has an entry for BEV-001
      final cokeBefore = container
          .read(catalogNotifierProvider)
          .products
          .firstWhere((p) => p.sku == 'BEV-001');
      final adjErr = await container
          .read(inventoryNotifierProvider.notifier)
          .adjustStock(
            productId: cokeBefore.id,
            movementType: StockAdjustmentType.purchaseReceive,
            qtyChange: 5,
            note: 'Restock before edit',
          );
      expect(adjErr, isNull);
      await tester.pumpAndSettle();

      // Open Product Actions -> Edit Product for BEV-001
      await tester.tap(find.byKey(const Key('stock_actions_BEV-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_product_BEV-001')));
      await tester.pumpAndSettle();

      // Tab 1 (Basic): edit product name
      await tester.enterText(
        find.byKey(const Key('edit_product_name_field')),
        'Coca-Cola Zero 330ml',
      );

      // Tab 2 (Price & Stock): edit retail price & cost price
      await tester.tap(find.byKey(const Key('edit_product_tab_pricing')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit_product_retail_field')),
        '1500',
      );
      await tester.enterText(
        find.byKey(const Key('edit_product_cost_field')),
        '1100',
      );

      // Save changes
      await tester.tap(find.byKey(const Key('edit_product_save_button')));
      await tester.pumpAndSettle();

      // Verify updated product in catalog & UI
      final cokeAfter = container
          .read(catalogNotifierProvider)
          .products
          .firstWhere((p) => p.sku == 'BEV-001');
      expect(cokeAfter.name, 'Coca-Cola Zero 330ml');
      expect(cokeAfter.defaultUnit.retailPrice, 1500);
      expect(cokeAfter.costPrice, 1100);
      expect(find.text('Coca-Cola Zero 330ml'), findsWidgets);

      // Open Per-Product Log dialog via product actions menu
      await tester.tap(find.byKey(const Key('stock_actions_BEV-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('product_log_BEV-001')));
      await tester.pumpAndSettle();

      // Stock Movements tab shows our +5 movement
      expect(find.textContaining('Restock before edit'), findsOneWidget);

      // Switch to Edit / Audit Log tab -> shows the product edit diff
      await tester.tap(find.byKey(const Key('product_log_tab_edits')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Coca-Cola Zero 330ml'), findsWidgets);
      expect(find.textContaining('1500'), findsWidgets);
    },
  );
}
