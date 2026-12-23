import 'package:corner_shop_mobile/data/hardware/scan_feedback_service.dart';
import 'package:corner_shop_mobile/main.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

class RecordingScanFeedbackService extends ScanFeedbackService {
  final List<({bool isSuccess, bool soundEnabled, bool vibrate})> events = [];

  int get successCount => events.where((e) => e.isSuccess).length;
  int get errorCount => events.where((e) => !e.isSuccess).length;

  @override
  Future<void> playSuccess({
    bool soundEnabled = true,
    bool vibrate = true,
  }) async {
    events.add((
      isSuccess: true,
      soundEnabled: soundEnabled,
      vibrate: vibrate,
    ));
  }

  @override
  Future<void> playError({
    bool soundEnabled = true,
    bool vibrate = true,
  }) async {
    events.add((
      isSuccess: false,
      soundEnabled: soundEnabled,
      vibrate: vibrate,
    ));
  }
}

void main() {
  testWidgets(
    'Phone opens camera directly in Continuous Scan mode with sound/vibration, cooldown, and +/- quantity controls',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final feedback = RecordingScanFeedbackService();
      void Function(String code)? simulateCameraDetect;
      var fakeNow = DateTime(2026, 12, 23, 10, 0, 0);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(),
            cameraScannerAvailableProvider.overrideWithValue(true),
            scanFeedbackProvider.overrideWithValue(feedback),
            scannerClockProvider.overrideWithValue(() => fakeNow),
            cameraPreviewBuilderProvider.overrideWithValue((context, onDetect) {
              simulateCameraDetect = onDetect;
              return const ColoredBox(
                key: Key('fake_camera_feed'),
                color: Colors.black87,
              );
            }),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );

      // Tap Scan on phone -> camera opens immediately without tapping "ကင်မရာဖွင့်မည်"
      await tester.tap(find.byKey(const Key('barcode_scan_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('scanner_camera_preview')), findsOneWidget);
      expect(find.byKey(const Key('fake_camera_feed')), findsOneWidget);
      expect(find.text('ဆက်တိုက်ဖတ်မည်'), findsOneWidget);
      expect(simulateCameraDetect, isNotNull);

      // 1. Scan first item ('1001' -> Coca-Cola 330ml ဘူး)
      simulateCameraDetect!('1001');
      await tester.pumpAndSettle();

      // Dialog stays open, feedback played, last-scanned card shows +1 & 1 ဘူး
      expect(find.byKey(const Key('barcode_scanner_dialog')), findsOneWidget);
      expect(feedback.successCount, 1);
      expect(feedback.events.last.soundEnabled, isTrue);
      expect(feedback.events.last.vibrate, isTrue);
      expect(find.byKey(const Key('scanner_last_scanned_card')), findsOneWidget);
      expect(find.text('Coca-Cola 330ml ဘူး'), findsWidgets);
      expect(find.text('1 ဘူး'), findsWidgets);
      expect(find.text('ပြီးပါပြီ (1)'), findsOneWidget);

      // 2. Duplicate camera frame of '1001' 200ms later -> ignored by 1200ms same-code cooldown
      fakeNow = fakeNow.add(const Duration(milliseconds: 200));
      simulateCameraDetect!('1001');
      await tester.pumpAndSettle();
      expect(feedback.successCount, 1);
      expect(find.text('ပြီးပါပြီ (1)'), findsOneWidget);

      // 3. Scan a different item ('1002' -> Alpine သောက်ရေသန့် 1L) 300ms later -> accepted immediately
      fakeNow = fakeNow.add(const Duration(milliseconds: 300));
      simulateCameraDetect!('1002');
      await tester.pumpAndSettle();

      expect(feedback.successCount, 2);
      expect(find.text('Alpine သောက်ရေသန့် 1L'), findsWidgets);
      expect(find.text('1 ပုလင်း'), findsWidgets);
      expect(find.text('ပြီးပါပြီ (2)'), findsOneWidget);

      // 4. Use + and - stepper buttons on the scanned item card
      await tester.tap(find.byKey(const Key('scanner_increment_qty_button')));
      await tester.pumpAndSettle();
      expect(feedback.successCount, 3);
      expect(find.text('2 ပုလင်း'), findsWidgets);
      expect(find.text('ပြီးပါပြီ (3)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('scanner_decrement_qty_button')));
      await tester.pumpAndSettle();
      expect(find.text('1 ပုလင်း'), findsWidgets);
      expect(find.text('ပြီးပါပြီ (2)'), findsOneWidget);

      // 5. Mute sound -> vibration still triggers with soundEnabled: false
      await tester.tap(find.byKey(const Key('scanner_sound_toggle_button')));
      await tester.pumpAndSettle();

      fakeNow = fakeNow.add(const Duration(milliseconds: 300));
      simulateCameraDetect!('1001');
      await tester.pumpAndSettle();

      expect(feedback.successCount, 4);
      expect(feedback.events.last.soundEnabled, isFalse);
      expect(feedback.events.last.vibrate, isTrue);
      expect(find.text('2 ဘူး'), findsWidgets);
      expect(find.text('ပြီးပါပြီ (3)'), findsOneWidget);

      // 6. Unknown barcode shows inline error banner + error feedback without closing camera
      fakeNow = fakeNow.add(const Duration(milliseconds: 300));
      simulateCameraDetect!('999999');
      await tester.pumpAndSettle();

      expect(feedback.errorCount, 1);
      expect(find.byKey(const Key('scanner_error_banner')), findsOneWidget);
      expect(find.byKey(const Key('barcode_scanner_dialog')), findsOneWidget);

      // 7. Tap Done -> closes scanner and keeps all 3 scanned items in cart
      await tester.tap(find.byKey(const Key('barcode_done_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('barcode_scanner_dialog')), findsNothing);
      await tester.tap(find.byKey(const Key('mobile_view_cart_button')));
      await tester.pumpAndSettle();

      expect(find.text('လက်ရှိအရောင်း (3)'), findsOneWidget);
    },
  );

  testWidgets(
    'Toggling to Single Scan mode scans one item and closes dialog automatically',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final feedback = RecordingScanFeedbackService();
      void Function(String code)? simulateCameraDetect;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(),
            cameraScannerAvailableProvider.overrideWithValue(true),
            scanFeedbackProvider.overrideWithValue(feedback),
            cameraPreviewBuilderProvider.overrideWithValue((context, onDetect) {
              simulateCameraDetect = onDetect;
              return const ColoredBox(color: Colors.black87);
            }),
          ],
          child: const CornerShopPosApp(),
        ),
      );
      await tester.pumpAndSettle();

      await loginThroughUi(
        tester,
        email: 'cashier@cornershop.local',
        password: 'Cashier@12345',
      );

      await tester.tap(find.byKey(const Key('barcode_scan_button')));
      await tester.pumpAndSettle();

      // Switch off Continuous Scan -> Single Scan mode
      await tester.tap(find.byKey(const Key('scanner_continuous_mode_chip')));
      await tester.pumpAndSettle();
      expect(find.text('တစ်ခုချင်းဖတ်မည်'), findsOneWidget);

      simulateCameraDetect!('1002');
      await tester.pumpAndSettle();

      // Closes immediately after 1 item
      expect(find.byKey(const Key('barcode_scanner_dialog')), findsNothing);
      expect(feedback.successCount, 1);

      await tester.tap(find.byKey(const Key('mobile_view_cart_button')));
      await tester.pumpAndSettle();
      expect(find.text('လက်ရှိအရောင်း (1)'), findsOneWidget);
    },
  );
}
