// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/cart_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/utils/pos_sync_policy.dart';
import '../local/datasources/local_datasource_interfaces.dart';
import '../local/session_preferences.dart';
import '../remote/dio_pos_api_client.dart';

/// Local-first sales repository.
/// Every sale is saved to the local database first. Server POS sync is off
/// by default, so sales stay on the device marked as synced. When
/// [enableServerSync] is true (and live mode is on), sales are saved as
/// PENDING and the sync engine sends them to the server later.
class SalesRepositoryImpl implements SalesRepository {
  SalesRepositoryImpl({
    required SessionPreferences preferences,
    required SalesLocalDataSource localDataSource,
    required DioPosApiClient apiClient,
    bool enableServerSync = serverPosSyncEnabledDefault,
  }) : _preferences = preferences,
       _local = localDataSource,
       _apiClient = apiClient,
       _enableServerSync = enableServerSync;

  final SessionPreferences _preferences;
  final SalesLocalDataSource _local;
  final DioPosApiClient _apiClient;
  final bool _enableServerSync;

  Future<bool> _isLive() async =>
      _enableServerSync && (await _preferences.load()).useLiveServer;

  @override
  Future<SaleReceipt> submitSale({
    required UserSession session,
    required PriceTier priceTier,
    required String priceListId,
    required List<CartLine> items,
    required int orderDiscount,
    required int taxAmount,
    required int grandTotal,
    required List<PaymentEntry> payments,
    required int tenderedTotal,
    required String receiptId,
    required String idempotencyKey,
    String? customerId,
    String? customerName,
  }) async {
    final live = await _isLive();
    return _local.recordLocalSale(
      session: session,
      priceTier: priceTier,
      priceListId: priceListId,
      items: items,
      orderDiscount: orderDiscount,
      taxAmount: taxAmount,
      grandTotal: grandTotal,
      payments: payments,
      tenderedTotal: tenderedTotal,
      receiptId: receiptId,
      idempotencyKey: idempotencyKey,
      customerId: customerId,
      customerName: customerName,
      syncStatus: live ? SyncStatus.pending : SyncStatus.synced,
    );
  }

  @override
  Future<List<SaleReceipt>> fetchSalesHistory({
    required UserSession session,
  }) async {
    final local = await _local.getSalesHistory();
    if (!await _isLive()) return local;
    if (local.isNotEmpty) return local;
    // First run in live mode: pull server history once to seed the local store.
    try {
      final remote = await _apiClient.fetchSalesHistory(session: session);
      await _local.cacheServerSales(remote, branchId: session.counter.id);
      return await _local.getSalesHistory();
    } on PosException catch (e) {
      if (e.code == 'NETWORK_ERROR') return local;
      rethrow;
    }
  }

  @override
  Future<int> syncPendingSales({required UserSession session}) async {
    final result = await syncPendingSalesDetailed(session: session);
    return result.syncedCount;
  }

  @override
  Future<SyncBatchResult> syncPendingSalesDetailed({
    required UserSession session,
    bool includeNeedsAttention = false,
  }) async {
    if (!await _isLive()) {
      return const SyncBatchResult(
        syncedCount: 0,
        remainingPendingCount: 0,
        needsAttentionCount: 0,
      );
    }

    final pending = await _local.getPendingSales(
      includeNeedsAttention: includeNeedsAttention,
    );
    var syncedCount = 0;
    var hadNetworkError = false;
    String? lastError;

    for (final record in pending) {
      if (record.items.isEmpty) {
        await _local.markSaleNeedsAttention(
          record.receipt.id,
          'အရောင်းပစ္စည်းအချက်အလက် မပြည့်စုံသဖြင့် Sync မလုပ်နိုင်ပါ။',
        );
        lastError = 'အရောင်းပစ္စည်းအချက်အလက် မပြည့်စုံပါ။';
        continue;
      }
      try {
        final serverReceipt = await _apiClient.submitSale(
          session: session,
          priceTier: record.receipt.priceTier,
          priceListId: record.priceListId,
          items: record.items,
          orderDiscount: record.receipt.orderDiscount,
          taxAmount: record.receipt.taxAmount,
          payments: record.payments,
          tenderedTotal: record.tenderedTotal,
          receiptId: record.receipt.id,
          idempotencyKey: record.idempotencyKey,
          customerId: record.customerId,
          customerName: record.receipt.customerName,
        );
        await _local.markSaleSynced(record.receipt.id, serverReceipt);
        syncedCount++;
      } on PosException catch (e) {
        if (e.code == 'NETWORK_ERROR') {
          hadNetworkError = true;
          lastError = e.message;
          break;
        }
        if (e.code == 'DUPLICATE_SALE' ||
            e.code == 'DUPLICATE_IDEMPOTENCY_KEY' ||
            e.code == 'IDEMPOTENCY_CONFLICT') {
          // Server already received and rejected duplicate UUID on an earlier attempt.
          await _local.markSaleIdSynced(record.receipt.id);
          syncedCount++;
        } else {
          await _local.markSaleNeedsAttention(record.receipt.id, e.message);
          lastError = e.message;
        }
      } catch (_) {
        const fallbackMsg =
            'Server မှ လက်မခံနိုင်သောကြောင့် စစ်ဆေးရန် လိုအပ်ပါသည်။';
        await _local.markSaleNeedsAttention(record.receipt.id, fallbackMsg);
        lastError = fallbackMsg;
      }
    }

    final history = await _local.getSalesHistory();
    final remainingPending = history
        .where((s) => s.syncStatus == SyncStatus.pending)
        .length;
    final needsAttention = history
        .where((s) => s.syncStatus == SyncStatus.needsAttention)
        .length;

    return SyncBatchResult(
      syncedCount: syncedCount,
      remainingPendingCount: remainingPending,
      needsAttentionCount: needsAttention,
      hadNetworkError: hadNetworkError,
      lastErrorMessage: lastError,
    );
  }

  @override
  Future<bool> checkConnectivity({required UserSession session}) async {
    if (!await _isLive()) return true;
    return _apiClient.checkServerReachable(token: session.token);
  }

  @override
  Future<SaleReceipt> voidOrRefundSale({
    required UserSession session,
    required String receiptId,
    required SaleStatus targetStatus,
    required String reason,
    required StaffMember approver,
    bool restockItems = true,
    Map<int, double>? partialRefundQtys,
  }) {
    return _local.voidOrRefundLocalSale(
      session: session,
      receiptId: receiptId,
      targetStatus: targetStatus,
      reason: reason,
      approver: approver,
      restockItems: restockItems,
      partialRefundQtys: partialRefundQtys,
    );
  }
}
