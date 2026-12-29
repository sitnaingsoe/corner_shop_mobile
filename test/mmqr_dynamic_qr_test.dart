import 'package:corner_shop_mobile/domain/entities/pos_enums.dart';
import 'package:corner_shop_mobile/domain/entities/shop_entities.dart';
import 'package:corner_shop_mobile/domain/utils/emvco_mmqr_builder.dart';
import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/widgets/checkout_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

String _buildStaticSampleQr({String merchantName = 'Corner Shop YGN'}) {
  final body = [
    const EmvTlvTag(id: '00', value: '01'),
    const EmvTlvTag(id: '01', value: '11'),
    const EmvTlvTag(id: '52', value: '5411'),
    const EmvTlvTag(id: '53', value: '104'),
    const EmvTlvTag(id: '58', value: 'MM'),
    EmvTlvTag(id: '59', value: merchantName),
    const EmvTlvTag(id: '60', value: 'Yangon'),
  ].map((t) => t.encoded).join();
  final withCrcPrefix = '${body}6304';
  return '$withCrcPrefix${EmvcoMmqrBuilder.crc16Ccitt(withCrcPrefix)}';
}

void main() {
  test('EmvcoMmqrBuilder computes standard CRC-16/CCITT-FALSE vector', () {
    expect(EmvcoMmqrBuilder.crc16Ccitt('123456789'), '29B1');
  });

  test('EmvcoMmqrBuilder validates payload and builds dynamic MMQR with amount & reference', () {
    final staticQr = _buildStaticSampleQr(merchantName: 'Golden Mart');
    expect(EmvcoMmqrBuilder.isValidPayload(staticQr), isTrue);
    expect(EmvcoMmqrBuilder.extractMerchantName(staticQr), 'Golden Mart');

    // Tampered CRC fails validation.
    final tampered = '${staticQr.substring(0, staticQr.length - 1)}0';
    if (tampered != staticQr) {
      expect(EmvcoMmqrBuilder.isValidPayload(tampered), isFalse);
    }

    final dynamicQr = EmvcoMmqrBuilder.buildDynamicPayload(
      basePayload: staticQr,
      amountMmk: 12500,
      reference: 'INV-2026-001',
    );
    expect(EmvcoMmqrBuilder.isValidPayload(dynamicQr), isTrue);

    final tags = EmvcoMmqrBuilder.parse(dynamicQr)!;
    final tagMap = {for (final t in tags) t.id: t.value};
    expect(tagMap['01'], '12'); // Dynamic
    expect(tagMap['53'], '104'); // MMK
    expect(tagMap['54'], '12500');
    expect(tagMap['59'], 'Golden Mart');
    expect(tagMap['62'], isNotNull);

    final subTags = EmvcoMmqrBuilder.parse(tagMap['62']!)!;
    expect(subTags.firstWhere((t) => t.id == '01').value, 'INV-2026-001');
  });

  test('EmvcoMmqrBuilder classifies and preserves KBZPay Personal / Static QR', () {
    const kbzPersonalQr = 'https://static.kbzpay.com/app/test-receive-qr-987654321';
    expect(
      EmvcoMmqrBuilder.classifyPayload(kbzPersonalQr),
      MmqrPayloadType.staticWalletQr,
    );
    expect(EmvcoMmqrBuilder.isSupportedPayload(kbzPersonalQr), isTrue);
    expect(EmvcoMmqrBuilder.supportsDynamicAmount(kbzPersonalQr), isFalse);
    expect(EmvcoMmqrBuilder.isValidPayload(kbzPersonalQr), isFalse);

    final checkoutPayload = EmvcoMmqrBuilder.buildCheckoutPayload(
      basePayload: kbzPersonalQr,
      amountMmk: 15000,
      reference: 'INV-009',
    );
    expect(checkoutPayload, kbzPersonalQr);

    // Corrupted EMVCo QR is still rejected.
    final brokenEmvco = '${_buildStaticSampleQr().substring(0, 20)}6304FFFF';
    expect(
      EmvcoMmqrBuilder.classifyPayload(brokenEmvco),
      MmqrPayloadType.invalidEmvco,
    );
    expect(EmvcoMmqrBuilder.isSupportedPayload(brokenEmvco), isFalse);
  });

  testWidgets('CheckoutDialog configures static MMQR, displays dynamic QR, and confirms payment', (tester) async {
    tester.view.physicalSize = const Size(1150, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final staticQr = _buildStaticSampleQr(merchantName: 'Corner Shop YGN');
    CheckoutOutcome? outcome;

    final container = ProviderContainer(overrides: [...testOverrides()]);
    addTearDown(container.dispose);

    // Sign in so MmqrProfileNotifier has an active shop/tenant id.
    expect(
      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
      isTrue,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open_checkout'),
                  onPressed: () async {
                    outcome = await showDialog<CheckoutOutcome>(
                      context: context,
                      builder: (_) => const CheckoutDialog(
                        totalDue: 12500,
                        isSubmitting: false,
                        customers: <Customer>[],
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_checkout')));
    await tester.pumpAndSettle();

    // Select mobile wallet -> tap MMQR button.
    await tester.tap(find.byKey(const Key('pay_method_MOBILE_WALLET')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('show_mmqr_qr_button')));
    await tester.pumpAndSettle();

    // Not configured yet -> opens setup dialog first.
    expect(find.byKey(const Key('mmqr_settings_dialog')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('mmqr_payload_field')), staticQr);
    await tester.pumpAndSettle();
    expect(find.text('QR ပုံစံ မှန်ကန်ပါသည် (CRC-16 OK)'), findsOneWidget);
    expect(find.text('Merchant: Corner Shop YGN'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mmqr_save_button')));
    await tester.pumpAndSettle();

    // Dynamic QR dialog opens immediately with embedded amount.
    expect(find.byKey(const Key('dynamic_mmqr_dialog')), findsOneWidget);
    expect(find.byKey(const Key('dynamic_mmqr_qr_image')), findsOneWidget);
    expect(find.text('12,500 ကျပ်'), findsWidgets);

    // Enter reference and confirm payment received.
    await tester.enterText(
      find.byKey(const Key('dynamic_mmqr_reference_field')),
      'KBZ-849201',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_mmqr_payment_button')));
    await tester.pumpAndSettle();

    expect(outcome, isNotNull);
    expect(outcome!.payments, hasLength(1));
    expect(outcome!.payments.first.method, PaymentMethod.mobileWallet);
    expect(outcome!.payments.first.amount, 12500);
    expect(outcome!.payments.first.referenceNo, 'KBZ-849201');
  });

  testWidgets('CheckoutDialog accepts KBZPay Personal QR and shows Static QR at checkout', (tester) async {
    tester.view.physicalSize = const Size(1150, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const kbzPersonalQr = '20001234567890KBZPAYPERSONALQR';
    CheckoutOutcome? outcome;

    final container = ProviderContainer(overrides: [...testOverrides()]);
    addTearDown(container.dispose);

    expect(
      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
      isTrue,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open_checkout'),
                  onPressed: () async {
                    outcome = await showDialog<CheckoutOutcome>(
                      context: context,
                      builder: (_) => const CheckoutDialog(
                        totalDue: 8500,
                        isSubmitting: false,
                        customers: <Customer>[],
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open_checkout')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pay_method_MOBILE_WALLET')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('show_mmqr_qr_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mmqr_settings_dialog')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('mmqr_payload_field')),
      kbzPersonalQr,
    );
    await tester.enterText(
      find.byKey(const Key('mmqr_merchant_name_field')),
      'Daw Mya KBZPay',
    );
    await tester.pumpAndSettle();
    expect(find.text('Static QR (KBZPay / Personal QR)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mmqr_save_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dynamic_mmqr_dialog')), findsOneWidget);
    expect(find.byKey(const Key('dynamic_mmqr_qr_image')), findsOneWidget);
    expect(find.byKey(const Key('static_qr_amount_notice')), findsOneWidget);
    expect(find.text('Daw Mya KBZPay'), findsOneWidget);
    expect(find.text('8,500 ကျပ်'), findsWidgets);

    await tester.tap(find.byKey(const Key('confirm_mmqr_payment_button')));
    await tester.pumpAndSettle();

    expect(outcome, isNotNull);
    expect(outcome!.payments, hasLength(1));
    expect(outcome!.payments.first.method, PaymentMethod.mobileWallet);
    expect(outcome!.payments.first.amount, 8500);
  });
}
