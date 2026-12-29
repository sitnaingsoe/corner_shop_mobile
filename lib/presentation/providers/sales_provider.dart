import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/sales_repository.dart';
import 'auth_provider.dart';
import 'catalog_provider.dart';
import 'credit_provider.dart';
import 'di_providers.dart';
import 'inventory_provider.dart';
import 'shift_provider.dart';

class SalesState {
  const SalesState({
    this.salesHistory = const [],
    this.isSyncing = false,
    this.isOnline = true,
    this.lastSyncedAt,
    this.lastSyncError,
  });

  final List<SaleReceipt> salesHistory;
  final bool isSyncing;
  final bool isOnline;
  final DateTime? lastSyncedAt;
  final String? lastSyncError;

  int get pendingSyncCount =>
      salesHistory.where((s) => s.syncStatus == SyncStatus.pending).length;

  int get needsAttentionCount => salesHistory
      .where((s) => s.syncStatus == SyncStatus.needsAttention)
      .length;

  int get syncedCount =>
      salesHistory.where((s) => s.syncStatus == SyncStatus.synced).length;

  int get unsyncedCount => pendingSyncCount + needsAttentionCount;

  List<SaleReceipt> get pendingReceipts =>
      salesHistory.where((s) => s.syncStatus == SyncStatus.pending).toList();

  List<SaleReceipt> get attentionReceipts => salesHistory
      .where((s) => s.syncStatus == SyncStatus.needsAttention)
      .toList();

  SyncHealthStatus get overallStatus {
    if (isSyncing) return SyncHealthStatus.syncing;
    if (needsAttentionCount > 0) return SyncHealthStatus.needsAttention;
    if (pendingSyncCount > 0) return SyncHealthStatus.waiting;
    return SyncHealthStatus.synced;
  }

  SalesState copyWith({
    List<SaleReceipt>? salesHistory,
    bool? isSyncing,
    bool? isOnline,
    Object? lastSyncedAt = _sentinel,
    Object? lastSyncError = _sentinel,
  }) {
    return SalesState(
      salesHistory: salesHistory ?? this.salesHistory,
      isSyncing: isSyncing ?? this.isSyncing,
      isOnline: isOnline ?? this.isOnline,
      lastSyncedAt: identical(lastSyncedAt, _sentinel)
          ? this.lastSyncedAt
          : lastSyncedAt as DateTime?,
      lastSyncError: identical(lastSyncError, _sentinel)
          ? this.lastSyncError
          : lastSyncError as String?,
    );
  }
}

const Object _sentinel = Object();

final salesNotifierProvider = NotifierProvider<SalesNotifier, SalesState>(
  SalesNotifier.new,
);

/// Manages completed sale receipts, visible sync health, and automatic connectivity-triggered sync.
class SalesNotifier extends Notifier<SalesState> {
  Timer? _connectivityTimer;
  bool _probing = false;

  @override
  SalesState build() {
    ref.onDispose(_stopMonitor);
    return const SalesState();
  }

  SalesRepository get _salesRepo => ref.read(salesRepositoryProvider);

  void _stopMonitor() {
    _connectivityTimer?.cancel();
    _connectivityTimer = null;
  }

  void _updateMonitorSchedule() {
    final useLiveServer = ref.read(
      authNotifierProvider.select((s) => s.useLiveServer),
    );
    final syncEnabled = ref.read(serverPosSyncEnabledProvider);
    final session = ref.read(authNotifierProvider.select((s) => s.session));
    final needsMonitoring =
        syncEnabled &&
        useLiveServer &&
        session != null &&
        (state.pendingSyncCount > 0 || !state.isOnline);

    if (!needsMonitoring) {
      _stopMonitor();
      return;
    }

    if (_connectivityTimer != null) return;
    final interval = ref.read(autoSyncIntervalProvider);
    if (interval == null) return;

    _connectivityTimer = Timer.periodic(interval, (_) {
      unawaited(probeConnectivityAndAutoSync());
    });
  }

  Future<void> refreshSalesHistory({UserSession? session}) async {
    final activeSession = session ?? ref.read(authNotifierProvider).session;
    if (activeSession == null) return;
    final history = await _salesRepo.fetchSalesHistory(session: activeSession);
    state = state.copyWith(salesHistory: history);
    _updateMonitorSchedule();
  }

  Future<void> handleSaleSubmitted(SaleReceipt receipt) async {
    final session = ref.read(authNotifierProvider).session;
    await refreshSalesHistory(session: session);
    final isLive =
        ref.read(serverPosSyncEnabledProvider) &&
        ref.read(authNotifierProvider).useLiveServer;
    if (!isLive) return;

    // Local-first: the sale is already saved locally as PENDING.
    // Probe connectivity and push it now when the server is reachable.
    if (receipt.syncStatus == SyncStatus.pending) {
      await probeConnectivityAndAutoSync();
      return;
    }

    // Already synced (non-pending): connectivity is healthy.
    state = state.copyWith(isOnline: true, lastSyncError: null);
    if (state.pendingSyncCount > 0) {
      await syncPendingSales();
    } else {
      _updateMonitorSchedule();
    }
  }

  Future<int> syncPendingSales({bool includeNeedsAttention = false}) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null || state.isSyncing) return 0;

    state = state.copyWith(isSyncing: true, lastSyncError: null);
    try {
      final result = await _salesRepo.syncPendingSalesDetailed(
        session: session,
        includeNeedsAttention: includeNeedsAttention,
      );
      final history = await _salesRepo.fetchSalesHistory(session: session);
      final now = DateTime.now();

      state = state.copyWith(
        salesHistory: history,
        isSyncing: false,
        isOnline: !result.hadNetworkError,
        lastSyncedAt:
            (result.syncedCount > 0 ||
                (!result.hadNetworkError && result.remainingPendingCount == 0))
            ? now
            : state.lastSyncedAt,
        lastSyncError: result.lastErrorMessage,
      );
      _updateMonitorSchedule();
      return result.syncedCount;
    } catch (_) {
      state = state.copyWith(
        isSyncing: false,
        lastSyncError: 'Sync လုပ်ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
      );
      _updateMonitorSchedule();
      return 0;
    }
  }

  /// Checks server reachability and automatically flushes waiting sales when connectivity returns.
  Future<bool> probeConnectivityAndAutoSync() async {
    final auth = ref.read(authNotifierProvider);
    final session = auth.session;
    if (!ref.read(serverPosSyncEnabledProvider) ||
        !auth.useLiveServer ||
        session == null) {
      _stopMonitor();
      return true;
    }
    if (_probing || state.isSyncing) return state.isOnline;

    _probing = true;
    try {
      final probe = ref.read(connectivityProbeProvider);
      final wasOffline = !state.isOnline;
      final onlineNow = await probe(session);

      if (!onlineNow) {
        if (state.isOnline) {
          state = state.copyWith(isOnline: false);
        }
        _updateMonitorSchedule();
        return false;
      }

      state = state.copyWith(
        isOnline: true,
        lastSyncError: wasOffline ? null : state.lastSyncError,
      );

      if (state.pendingSyncCount > 0) {
        await syncPendingSales();
      } else {
        _updateMonitorSchedule();
      }
      return true;
    } finally {
      _probing = false;
    }
  }

  Future<SaleReceipt> voidOrRefundSale({
    required String receiptId,
    required SaleStatus targetStatus,
    required String reason,
    StaffMember? approvedBy,
    bool restockItems = true,
    Map<int, double>? partialRefundQtys,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) {
      throw const PosException('အကောင့်ဝင်ရောက်ထားခြင်း မရှိပါ။');
    }

    final approver =
        approvedBy ??
        (session.role.isManagerOrOwner
            ? StaffMember(
                userId: session.userId,
                email: session.email,
                fullName: session.fullName,
                role: session.role,
                pin: '',
              )
            : null);

    if (approver == null || !approver.role.isManagerOrOwner) {
      throw const PosException(
        'ဘောင်ချာဖျက်ခြင်း/ငွေပြန်အမ်းခြင်းအတွက် Manager PIN ခွင့်ပြုချက် လိုအပ်ပါသည်။',
      );
    }

    final updatedReceipt = await _salesRepo.voidOrRefundSale(
      session: session,
      receiptId: receiptId,
      targetStatus: targetStatus,
      reason: reason,
      approver: approver,
      restockItems: restockItems,
      partialRefundQtys: partialRefundQtys,
    );

    await Future.wait([
      refreshSalesHistory(session: session),
      ref
          .read(catalogNotifierProvider.notifier)
          .refreshCatalog(session: session),
      ref.read(inventoryNotifierProvider.notifier).refreshReports(),
      ref
          .read(shiftNotifierProvider.notifier)
          .refreshShiftState(session: session),
      ref
          .read(creditNotifierProvider.notifier)
          .refreshCreditState(session: session),
    ]);

    return updatedReceipt;
  }

  void reset() {
    _stopMonitor();
    state = const SalesState();
  }

  /// Updates delivery status / address / date / fee for a local sale receipt
  /// (used by Cabinet / Furniture deposit & delivery workflow).
  Future<SaleReceipt?> updateSaleDelivery({
    required String saleId,
    DeliveryStatus? deliveryStatus,
    String? deliveryAddress,
    DateTime? deliveryDate,
    int? deliveryFee,
  }) async {
    final updated = await ref
        .read(salesLocalDataSourceProvider)
        .updateLocalSaleDelivery(
          saleId: saleId,
          deliveryStatus: deliveryStatus,
          deliveryAddress: deliveryAddress,
          deliveryDate: deliveryDate,
          deliveryFee: deliveryFee,
        );
    if (updated != null) {
      final nextHistory = state.salesHistory
          .map((r) => r.id == updated.id ? updated : r)
          .toList();
      state = state.copyWith(salesHistory: nextHistory);
    }
    return updated;
  }
}
