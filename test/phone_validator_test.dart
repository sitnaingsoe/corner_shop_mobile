import 'package:corner_shop_mobile/domain/errors/pos_failure.dart';
import 'package:corner_shop_mobile/domain/utils/phone_validator.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  test('PhoneValidator accepts valid Myanmar, landline, intl, and empty numbers', () {
    expect(PhoneValidator.isValidOptional(null), isTrue);
    expect(PhoneValidator.isValidOptional(''), isTrue);
    expect(PhoneValidator.isValidOptional('   '), isTrue);
    expect(PhoneValidator.isValidOptional('09123456789'), isTrue);
    expect(PhoneValidator.isValidOptional('09-123-456-789'), isTrue);
    expect(PhoneValidator.isValidOptional('09 420 123 456'), isTrue);
    expect(PhoneValidator.isValidOptional('+959123456789'), isTrue);
    expect(PhoneValidator.isValidOptional('959123456789'), isTrue);
    expect(PhoneValidator.isValidOptional('+95911111111'), isTrue);
    expect(PhoneValidator.isValidOptional('01-234567'), isTrue);
    expect(PhoneValidator.isValidOptional('+66812345678'), isTrue);
  });

  test('PhoneValidator rejects invalid characters, too-short, and malformed numbers', () {
    expect(PhoneValidator.isValidOptional('abc'), isFalse);
    expect(PhoneValidator.isValidOptional('09123abc'), isFalse);
    expect(PhoneValidator.isValidOptional('12345'), isFalse);
    expect(PhoneValidator.isValidOptional('091234'), isFalse);
    expect(PhoneValidator.isValidOptional('091234567890123456'), isFalse);
    expect(PhoneValidator.isValidOptional('999999999'), isFalse);
  });

  test('createLocalCustomer and saveLocalSupplier reject invalid phone numbers', () async {
    final container = ProviderContainer(overrides: [...testOverrides()]);
    addTearDown(container.dispose);

    expect(
      await container
          .read(authNotifierProvider.notifier)
          .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
      isTrue,
    );
    final session = container.read(authNotifierProvider).session!;
    final ds = container.read(posLocalDataSourceProvider);

    expect(
      () => ds.createLocalCustomer(
        name: 'Bad Phone Customer',
        phone: '09-abc-123',
        creditLimit: 10000,
      ),
      throwsA(
        isA<PosException>().having((e) => e.code, 'code', 'INVALID_PHONE'),
      ),
    );

    expect(
      () => ds.saveLocalSupplier(
        session: session,
        name: 'Bad Phone Supplier',
        phone: '12345',
      ),
      throwsA(
        isA<PosException>().having((e) => e.code, 'code', 'INVALID_PHONE'),
      ),
    );

    // Valid phone succeeds
    final customer = await ds.createLocalCustomer(
      name: 'Valid Customer',
      phone: '09-420-123-456',
      creditLimit: 10000,
    );
    expect(customer.phone, '09-420-123-456');
  });
}
