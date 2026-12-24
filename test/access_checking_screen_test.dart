import 'dart:async';

import 'package:corner_shop_mobile/domain/entities/account_entities.dart';
import 'package:corner_shop_mobile/domain/repositories/platform_account_repository.dart';
import 'package:corner_shop_mobile/main.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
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
}
