// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/account_entities.dart';
import '../../domain/repositories/platform_account_repository.dart';
import '../local/auth_local_store.dart';
import '../local/session_preferences.dart';
import '../remote/dio_platform_account_api_client.dart';

/// Manages Platform Admin account/license data separately from POS data.
/// Account and license data always come from the live server.
class PlatformAccountRepositoryImpl implements PlatformAccountRepository {
  PlatformAccountRepositoryImpl({
    required this.preferences,
    required AuthLocalStore authStore,
    required DioPlatformAccountApiClient apiClient,
  }) : _authStore = authStore,
       _apiClient = apiClient;

  final SessionPreferences preferences;
  final AuthLocalStore _authStore;
  final DioPlatformAccountApiClient _apiClient;

  @override
  Future<PlatformAccount> fetchAccount({
    required String token,
    required String tenantId,
  }) async {
    final remote = await _apiClient.fetchAccount(
      token: token,
      tenantId: tenantId,
    );
    await _authStore.saveCachedAccount(remote);
    return remote;
  }

  @override
  Future<ShopLicense> fetchLicense({
    required String token,
    required String tenantId,
  }) async {
    final remote = await _apiClient.fetchLicense(
      token: token,
      tenantId: tenantId,
    );
    await _authStore.saveCachedLicense(remote);
    return remote;
  }

  @override
  Future<PlatformAccount?> getCachedAccount() => _authStore.loadCachedAccount();

  @override
  Future<ShopLicense?> getCachedLicense() => _authStore.loadCachedLicense();

  @override
  Future<DateTime?> getLastVerifiedAt() => _authStore.loadLastVerifiedAt();

  @override
  Future<void> saveLastVerifiedAt(DateTime? verifiedAt) =>
      _authStore.saveLastVerifiedAt(verifiedAt);

  @override
  Future<void> clearCache() => _authStore.clearPlatformCache();
}
