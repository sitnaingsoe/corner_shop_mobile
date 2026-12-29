import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:corner_shop_mobile/domain/entities/account_entities.dart';
import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/entities/shop_entities.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/widgets/pin_dialogs.dart';
import 'package:corner_shop_mobile/presentation/widgets/staff_management_dialog.dart';

class _StubAuthNotifier extends AuthNotifier {
  _StubAuthNotifier(this._initialState);

  final AuthState _initialState;

  @override
  AuthState build() => _initialState;
}

void main() {
  testWidgets('StaffPinSwitchDialog numeric PIN pad appends, backspaces, and clears', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          enablePersistenceProvider.overrideWithValue(false),
          authNotifierProvider.overrideWith(
            () => _StubAuthNotifier(const AuthState(isDemoMode: true)),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: StaffPinSwitchDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final digit in ['1', '2', '3', '4', '5', '6', '7']) {
      await tester.tap(find.byKey(Key('pin_pad_digit_$digit')));
    }
    await tester.pump();

    TextField pinField() =>
        tester.widget<TextField>(find.byKey(const Key('staff_pin_field')));

    expect(pinField().autofocus, isFalse);
    expect(pinField().keyboardType, TextInputType.none);
    expect(pinField().controller?.text, '123456');

    await tester.tap(find.byKey(const Key('pin_pad_backspace')));
    await tester.pump();
    expect(pinField().controller?.text, '12345');

    await tester.tap(find.byKey(const Key('pin_pad_clear')));
    await tester.pump();
    expect(pinField().controller?.text, '');

    // Rejects PIN shorter than 4 digits
    await tester.tap(find.byKey(const Key('pin_pad_digit_1')));
    await tester.tap(find.byKey(const Key('pin_pad_digit_2')));
    await tester.tap(find.byKey(const Key('pin_pad_digit_3')));
    await tester.tap(find.byKey(const Key('confirm_staff_pin_button')));
    await tester.pump();
    expect(find.text('PIN နံပါတ် အနည်းဆုံး ၄ လုံး ထည့်သွင်းပါ။'), findsOneWidget);
  });

  testWidgets('ManagerApprovalDialog numeric PIN pad populates field up to 6 digits', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          enablePersistenceProvider.overrideWithValue(false),
          authNotifierProvider.overrideWith(
            () => _StubAuthNotifier(const AuthState(isDemoMode: true)),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: ManagerApprovalDialog(actionTitle: 'လျှော့ဈေး ခွင့်ပြုရန်'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final digit in ['9', '8', '7', '6', '5', '4', '3']) {
      await tester.tap(find.byKey(Key('pin_pad_digit_$digit')));
    }
    await tester.pump();

    final pinField = tester.widget<TextField>(
      find.byKey(const Key('manager_pin_field')),
    );
    expect(pinField.controller?.text, '987654');
  });

  testWidgets('StaffManagementDialog displays demo staff list and plan quota badge', (
    tester,
  ) async {
    const demoSession = UserSession(
      userId: 'owner-1',
      email: 'owner@demo.local',
      fullName: 'ဦးမောင်မောင်',
      role: UserRole.owner,
      token: '',
      shop: ShopInfo(
        id: 'shop-1',
        name: 'Demo Shop',
        slug: 'demo-shop',
        currencyCode: 'MMK',
      ),
      counter: CounterInfo(id: 'branch-1', code: 'MAIN', name: 'Main Counter'),
    );

    const demoLicense = ShopLicense(
      id: 'lic-1',
      tenantId: 'shop-1',
      planName: 'Pro',
      status: LicenseStatus.active,
      maxStaff: 5,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          enablePersistenceProvider.overrideWithValue(false),
          authNotifierProvider.overrideWith(
            () => _StubAuthNotifier(
              const AuthState(
                useLiveServer: false,
                isDemoMode: true,
                session: demoSession,
                license: demoLicense,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: StaffManagementDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('staff_quota_badge')), findsOneWidget);
    expect(find.text('ဝန်ထမ်း: 3 / 5 ဦး'), findsOneWidget);
    expect(find.byKey(const Key('staff_demo_banner')), findsOneWidget);
    expect(find.byKey(const Key('add_staff_button')), findsOneWidget);
    expect(find.text('ဦးမောင်မောင်'), findsOneWidget);
    expect(find.text('မန်နေဂျာ (Demo)'), findsOneWidget);
    expect(find.text('ငွေကိုင်ဝန်ထမ်း (Demo)'), findsOneWidget);
  });
}
