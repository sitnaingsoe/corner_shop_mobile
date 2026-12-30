import 'dart:async';

import 'package:corner_shop_mobile/domain/entities/account_entities.dart';
import 'package:corner_shop_mobile/main.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

class _DelayedPlatformAccountRepository extends FakePlatformAccountRepository {
  _DelayedPlatformAccountRepository(this.gate);

  final Completer<void> gate;

  @override
  Future<ShopLicense> fetchLicense({
    required String token,
    required String tenantId,
  }) async {
    await gate.future;
    return super.fetchLicense(token: token, tenantId: tenantId);
  }
}

void main() {
  testWidgets(
    'Login shows checking spinner instead of license-expired screen while license check is in flight',
    (tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final gate = Completer<void>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(),
            platformAccountRepositoryProvider.overrideWithValue(
              _DelayedPlatformAccountRepository(gate),
            ),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'owner@cornershop.local',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Owner@12345',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Must show checking indicator, NOT the license expired / internet warning!
      expect(find.byKey(const Key('access_checking_screen')), findsOneWidget);
      expect(find.byKey(const Key('access_blocked_screen')), findsNothing);

      // Complete the server license check -> transitions directly into POS.
      gate.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('access_checking_screen')), findsNothing);
      expect(find.byKey(const Key('access_blocked_screen')), findsNothing);
      expect(find.byKey(const Key('pos_account_menu')), findsOneWidget);
    },
  );

  testWidgets(
    'Expired license keeps session and tenant on blocked screen and loads POS data on retry',
    (tester) async {
      tester.view.physicalSize = const Size(1150, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakePlatform = FakePlatformAccountRepository()
        ..license = ShopLicense(
          id: 'lic-expired',
          tenantId: DemoAccountData.demoShop.id,
          planName: 'Standard',
          status: LicenseStatus.expired,
          expiresAt: DateTime.now().subtract(const Duration(days: 10)),
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(),
            platformAccountRepositoryProvider.overrideWithValue(fakePlatform),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'owner@cornershop.local',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Owner@12345',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      // Must show the blocked screen (with Backup & Retry) and keep tenant ID,
      // instead of logging out and losing access to local data.
      expect(find.byKey(const Key('access_blocked_screen')), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(const Key('access_blocked_screen'))),
      );
      expect(
        container.read(activeTenantIdProvider),
        DemoAccountData.demoShop.id,
      );

      // Renew license and tap retry -> opens POS and loads catalog data.
      fakePlatform.license = DemoAccountData.demoLicense;
      await container.read(authNotifierProvider.notifier).retryAccountCheck();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('access_blocked_screen')), findsNothing);
      expect(find.byKey(const Key('pos_account_menu')), findsOneWidget);
      expect(container.read(catalogNotifierProvider).products, isNotEmpty);
    },
  );
}
