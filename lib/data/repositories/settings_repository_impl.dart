// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/repositories/settings_repository.dart';
import '../local/session_preferences.dart';
import '../remote/dio_auth_api_client.dart';
import '../remote/dio_platform_account_api_client.dart';
import '../remote/dio_pos_api_client.dart';

/// App connection/tax settings stored in [SessionPreferences].
class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl({
    required SessionPreferences preferences,
    required DioPosApiClient posApiClient,
    required DioAuthApiClient authApiClient,
    required DioPlatformAccountApiClient platformApiClient,
  }) : _preferences = preferences,
       _posApiClient = posApiClient,
       _authApiClient = authApiClient,
       _platformApiClient = platformApiClient;

  final SessionPreferences _preferences;
  final DioPosApiClient _posApiClient;
  final DioAuthApiClient _authApiClient;
  final DioPlatformAccountApiClient _platformApiClient;

  void _applyBaseUrl(String baseUrl) {
    _posApiClient.updateBaseUrl(baseUrl);
    _authApiClient.updateBaseUrl(baseUrl);
    _platformApiClient.updateBaseUrl(baseUrl);
  }

  @override
  Future<ConnectionConfig> loadConnectionConfig() async {
    final config = await _preferences.load();
    _applyBaseUrl(config.baseUrl);
    return config;
  }

  @override
  Future<void> saveConnectionModeAndUrl({
    required bool useLiveServer,
    required String baseUrl,
  }) async {
    await _preferences.saveModeAndUrl(
      useLiveServer: useLiveServer,
      baseUrl: baseUrl,
    );
    final config = await _preferences.load();
    _applyBaseUrl(config.baseUrl);
  }

  @override
  Future<void> saveTaxSettings({
    required TaxMode taxMode,
    required double taxRatePercent,
  }) {
    return _preferences.saveTaxSettings(
      taxMode: taxMode,
      taxRatePercent: taxRatePercent,
    );
  }
}
