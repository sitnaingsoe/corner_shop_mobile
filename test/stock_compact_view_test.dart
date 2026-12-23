import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:corner_shop_mobile/presentation/providers/pos_providers.dart';
import 'package:corner_shop_mobile/presentation/screens/inventory_screen.dart';
import 'package:corner_shop_mobile/presentation/theme/pos_theme.dart';

import 'support/test_support.dart';

void main() {
  testWidgets(
    'Stock screen defaults to compact view on mobile, expands details on tap, and toggles to detailed view',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(overrides: testOverrides());
      addTearDown(container.dispose);

      final loggedIn = await container
          .read(authNotifierProvider.notifier)
          .login(
            email: 'owner@cornershop.local',
            password: 'Owner@12345',
          );
      expect(loggedIn, isTrue);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildPosTheme(),
            home: const Scaffold(body: InventoryView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Defaults to compact rows
      final rowFinder = find.byKey(const Key('compact_stock_row_BEV-001'));
      expect(rowFinder, findsOneWidget);

      // Tap row to expand details drawer
      await tester.tap(rowFinder);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('compact_stock_details_BEV-001')),
        findsOneWidget,
      );

      // Switch to detailed view
      await tester.tap(find.byKey(const Key('inv_view_detailed')));
      await tester.pumpAndSettle();
      expect(rowFinder, findsNothing);
      expect(find.byKey(const Key('stock_actions_BEV-001')), findsOneWidget);

      // Switch back to compact view
      await tester.tap(find.byKey(const Key('inv_view_compact')));
      await tester.pumpAndSettle();
      expect(rowFinder, findsOneWidget);
    },
  );
}
