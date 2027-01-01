// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../../domain/utils/pos_sync_policy.dart';
import '../local/datasources/local_datasource_interfaces.dart';
import '../local/session_preferences.dart';
import '../remote/dio_pos_api_client.dart';

/// Local-first inventory repository.
/// Stock levels, movements, thresholds and cost prices are managed in the
/// local database. Server POS sync is off by default. When [enableServerSync]
/// is true (and live mode is on), stock changes are also pushed to the server
/// when it is reachable; local data always stays the source of truth.
class InventoryRepositoryImpl implements InventoryRepository {
  InventoryRepositoryImpl({
    required SessionPreferences preferences,
    required InventoryLocalDataSource localDataSource,
    required DioPosApiClient apiClient,
    bool enableServerSync = serverPosSyncEnabledDefault,
  }) : _preferences = preferences,
       _local = localDataSource,
       _apiClient = apiClient,
       _enableServerSync = enableServerSync;

  final SessionPreferences _preferences;
  final InventoryLocalDataSource _local;
  final DioPosApiClient _apiClient;
  final bool _enableServerSync;

  Future<bool> _isLive() async =>
      _enableServerSync && (await _preferences.load()).useLiveServer;

  @override
  Future<InventorySnapshot> fetchInventory({
    required UserSession session,
  }) async {
    return _local.getInventorySnapshot();
  }

  @override
  Future<void> adjustInventory({
    required UserSession session,
    required String productId,
    required StockAdjustmentType movementType,
    required double qtyChange,
    String? note,
    DateTime? expiryDate,
  }) async {
    final live = await _isLive();
    await _local.adjustLocalStock(
      session: session,
      productId: productId,
      movementType: movementType,
      qtyChange: qtyChange,
      note: note,
      expiryDate: expiryDate,
      syncStatus: live ? SyncStatus.pending : SyncStatus.synced,
    );
    if (live) {
      // Best-effort server push; the local change is already saved.
      try {
        await _apiClient.adjustInventory(
          token: session.token,
          tenantId: session.shop.id,
          counterId: session.counter.id,
          productId: productId,
          movementType: movementType,
          qtyChange: qtyChange,
          note: note,
        );
      } on PosException catch (_) {
        // Keep local change; it stays PENDING for later sync.
      }
    }
  }

  @override
  Future<void> updateLowStockThreshold({
    required UserSession session,
    required String productId,
    required double lowStockThreshold,
  }) async {
    await _local.updateLowStockThreshold(productId, lowStockThreshold);
  }

  @override
  Future<void> updateCostPrice({
    required UserSession session,
    required String productId,
    required int costPrice,
  }) async {
    await _local.updateProductCostPrice(productId, costPrice);
  }

  @override
  Future<DailySalesSummary> fetchDailySummary({
    required UserSession session,
    DateTime? date,
    DateTime? endDate,
  }) async {
    return _local.getLocalDailySummary(date: date, endDate: endDate);
  }

  @override
  Future<List<LowStockItem>> fetchLowStockItems({
    required UserSession session,
  }) async {
    return _local.getLocalLowStockItems(session.counter.id);
  }

  @override
  Future<List<ExpiringStockItem>> fetchExpiringStockItems({
    required UserSession session,
    int withinDays = 30,
  }) async {
    return _local.getLocalExpiringStockItems(withinDays: withinDays);
  }
}
