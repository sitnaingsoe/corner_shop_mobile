import 'package:corner_shop_mobile/main.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/widgets/backup_restore_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  testWidgets(
    'Tablet shows left NavigationRail (compact & expanded) with Backup/Restore and all modules',
    (tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [...testOverrides()],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'owner@cornershop.local',
        password: 'Owner@12345',
      );

      final railFinder = find.byKey(const Key('tablet_navigation_rail'));
      expect(railFinder, findsOneWidget);
      expect(tester.getSize(railFinder).width, 86);

      // In compact rail mode on tablet, Backup / Restore is directly visible & tappable
      await tester.tap(find.byKey(const Key('nav_action_backup_restore')));
      await tester.pumpAndSettle();
      expect(find.byType(BackupRestoreDialog), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pumpAndSettle();
      expect(find.byType(BackupRestoreDialog), findsNothing);

      // Expand left NavigationRail into full grouped sidebar
      await tester.tap(find.byKey(const Key('tablet_nav_rail_toggle')));
      await tester.pumpAndSettle();
      expect(tester.getSize(railFinder).width, 252);
      expect(find.text('အရောင်းစနစ်'), findsOneWidget);
      expect(find.text('ငွေစာရင်းနှင့် သုံးသပ်ချက်'), findsOneWidget);
      expect(find.text('ကုန်ပစ္စည်းနှင့် အဝယ်'), findsOneWidget);

      // Navigate directly to Purchase Orders, Suppliers, and AP from the left rail
      await tester.tap(find.byKey(const Key('nav_tab_inventory')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inv_section_stock')), findsNothing);
      expect(find.byKey(const Key('inv_section_po')), findsNothing);
      expect(find.byKey(const Key('inv_section_suppliers')), findsNothing);

      await tester.tap(find.byKey(const Key('nav_tab_purchaseOrders')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tablet_cart_panel')), findsNothing);

      await tester.tap(find.byKey(const Key('nav_tab_suppliers')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_accountsPayable')));
      await tester.pumpAndSettle();

      // Scroll expanded rail down to System Settings & Backup / Restore
      final railScrollable = find
          .descendant(of: railFinder, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('nav_action_backup_restore')),
        120,
        scrollable: railScrollable,
      );
      expect(find.text('စနစ်နှင့် ဆက်တင်'), findsOneWidget);
      await tester.tap(find.byKey(const Key('nav_action_backup_restore')));
      await tester.pumpAndSettle();
      expect(find.byType(BackupRestoreDialog), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pumpAndSettle();

      // Collapse rail back to compact 86px mode and return to POS Register
      await tester.tap(find.byKey(const Key('tablet_nav_rail_toggle')));
      await tester.pumpAndSettle();
      expect(tester.getSize(railFinder).width, 86);

      await tester.tap(find.byKey(const Key('nav_tab_register')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tablet_cart_panel')), findsOneWidget);
    },
  );

  testWidgets(
    'Phone Drawer and Cashier role permissions match Tablet NavigationRail uniformly',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [...testOverrides()],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );

      expect(find.byKey(const Key('tablet_navigation_rail')), findsNothing);

      // Open Phone Drawer
      final scaffoldState = tester.firstState<ScaffoldState>(
        find.byType(Scaffold),
      );
      scaffoldState.openDrawer();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('phone_navigation_drawer')), findsOneWidget);
      // Cashier does not have supplier/PO management permissions on either Phone or Tablet
      expect(
        find.byKey(const Key('drawer_tab_purchaseOrders')),
        findsNothing,
      );

      final drawerScrollable = find
          .descendant(
            of: find.byKey(const Key('phone_navigation_drawer')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('drawer_backup_restore')),
        120,
        scrollable: drawerScrollable,
      );
      expect(find.byKey(const Key('drawer_backup_restore')), findsOneWidget);
      expect(find.byKey(const Key('drawer_cash_in_out')), findsOneWidget);
    },
  );
}
