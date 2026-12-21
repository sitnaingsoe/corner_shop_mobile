import '../entities/account_entities.dart';

/// Account and license data managed by Platform Admin.
/// Kept separate from POS business data.
abstract class PlatformAccountRepository {
  Future<PlatformAccount> fetchAccount({
    required String token,
    required String tenantId,
  });

  Future<ShopLicense> fetchLicense({
    required String token,
    required String tenantId,
  });

  Future<PlatformAccount?> getCachedAccount();

  Future<ShopLicense?> getCachedLicense();

  Future<DateTime?> getLastVerifiedAt();

  Future<void> saveLastVerifiedAt(DateTime? verifiedAt);

  Future<void> clearCache();
}
