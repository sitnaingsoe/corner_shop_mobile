import '../../domain/entities/account_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/errors/pos_failure.dart';
import 'dio_api_base.dart';

/// Reads the authenticated account and the selected shop's license.
class DioPlatformAccountApiClient extends DioApiBase {
  DioPlatformAccountApiClient({required super.baseUrl, super.dio});

  Future<PlatformAccount> fetchAccount({
    required String token,
    required String tenantId,
  }) async {
    final data = await request('GET', '/api/v1/auth/me', token: token);
    final user = data['user'] as Map<String, dynamic>?;
    final memberships = (data['memberships'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final matches = memberships.where((m) => m['tenantId'] == tenantId);
    if (data['actorType'] != 'USER' || user == null || matches.isEmpty) {
      throw const PosException(
        'ဤဆိုင်အတွက် အသုံးပြုခွင့် မရှိပါ။',
        code: 'FORBIDDEN',
      );
    }
    final role = matches.first['role'] as String?;
    if (user['id'] is! String ||
        user['email'] is! String ||
        user['fullName'] is! String ||
        !UserRole.values.any((r) => r.apiValue == role)) {
      throw const PosException(
        'Account response မမှန်ပါ။',
        code: 'INVALID_ACCOUNT_RESPONSE',
      );
    }
    return PlatformAccount(
      userId: user['id'] as String,
      email: user['email'] as String,
      fullName: user['fullName'] as String,
      role: UserRole.fromApi(role!),
      isActive: true,
    );
  }

  Future<ShopLicense> fetchLicense({
    required String token,
    required String tenantId,
  }) async {
    final data = await request(
      'GET',
      '/api/v1/auth/license',
      token: token,
      tenantId: tenantId,
    );
    final tenant = data['tenant'] as Map<String, dynamic>?;
    final subscription = data['subscription'] as Map<String, dynamic>?;
    final plan = subscription?['plan'] as Map<String, dynamic>?;
    final expiresAt = DateTime.tryParse(
      subscription?['endsAt'] as String? ?? '',
    );
    if (tenant?['id'] != tenantId ||
        data['canUseApp'] is! bool ||
        data['status'] is! String ||
        (data['canUseApp'] == true &&
            (subscription?['id'] is! String ||
                plan?['name'] is! String ||
                expiresAt == null ||
                data['status'] != 'ACTIVE'))) {
      throw const PosException(
        'License response မမှန်ပါ။',
        code: 'INVALID_LICENSE_RESPONSE',
      );
    }
    final status = tenant?['status'] != 'ACTIVE'
        ? LicenseStatus.suspended
        : data['canUseApp'] == true
        ? LicenseStatus.active
        : LicenseStatus.fromApi(
            data['status'] == 'ACTIVE' ? 'SUSPENDED' : data['status'] as String,
          );
    final businessType = StoreBusinessType.fromApi(
      (tenant?['businessType'] ?? plan?['businessType']) as String?,
    );
    final rawFeatures = tenant?['features'] ?? plan?['features'];
    final features = rawFeatures is Map<String, dynamic>
        ? ShopFeatureFlags.fromJson(rawFeatures, fallbackType: businessType)
        : null;
    return ShopLicense(
      id: subscription?['id'] as String? ?? 'license-$tenantId',
      tenantId: tenantId,
      planName: plan?['name'] as String? ?? '-',
      status: status,
      expiresAt: expiresAt,
      maxCounters: (plan?['maxBranches'] as num?)?.toInt(),
      maxStaff: (plan?['maxUsers'] as num?)?.toInt(),
      warningAt: DateTime.tryParse(data['warningAt'] as String? ?? ''),
      businessType: businessType,
      features: features,
    );
  }
}
