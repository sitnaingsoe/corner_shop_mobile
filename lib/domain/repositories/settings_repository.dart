import '../entities/pos_enums.dart';
import '../entities/shop_entities.dart';

/// App-level connection and tax settings (not account/license data).
abstract class SettingsRepository {
  Future<ConnectionConfig> loadConnectionConfig();

  Future<void> saveConnectionModeAndUrl({
    required bool useLiveServer,
    required String baseUrl,
  });

  Future<void> saveTaxSettings({
    required TaxMode taxMode,
    required double taxRatePercent,
  });
}
