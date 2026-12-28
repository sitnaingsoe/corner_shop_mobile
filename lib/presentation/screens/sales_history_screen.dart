import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/sale_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/di_providers.dart';
import '../providers/sales_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import '../l10n/app_language.dart';
import '../widgets/date_filter_bar.dart';
import '../widgets/pos_ui_kit.dart';
import '../widgets/receipt_dialog.dart';
import '../widgets/sync_status_dialog.dart';

enum _ReceiptQuickFilter {
  all,
  completed,
  refunded,
  voided,
  pendingDelivery,
  unsynced,
}

class SalesHistoryView extends ConsumerStatefulWidget {
  const SalesHistoryView({super.key});

  @override
  ConsumerState<SalesHistoryView> createState() => _SalesHistoryViewState();
}

class _SalesHistoryViewState extends ConsumerState<SalesHistoryView> {
  bool _refreshing = false;
  _ReceiptQuickFilter _quickFilter = _ReceiptQuickFilter.all;
  final _searchCtrl = TextEditingController();
  String _search = '';
  DateFilterSelection _dateFilter = const DateFilterSelection.all();

  @override
  void initState() {
    super.initState();
    Future.microtask(_refresh);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      await ref.read(salesNotifierProvider.notifier).refreshSalesHistory();
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _syncNow(SalesState salesState) async {
    final synced = await ref
        .read(salesNotifierProvider.notifier)
        .syncPendingSales(
          includeNeedsAttention: salesState.needsAttentionCount > 0,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          synced > 0
              ? 'Pending အရောင်း $synced ခု Sync လုပ်ပြီးပါပြီ'
              : 'Sync စစ်ဆေးမှု ပြီးဆုံးပါပြီ',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openReceipt(SaleReceipt receipt) {
    showDialog<void>(
      context: context,
      builder: (_) => ReceiptDialog(receipt: receipt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final salesState = ref.watch(salesNotifierProvider);
    final useLive = ref.watch(
      authNotifierProvider.select((s) => s.useLiveServer),
    );
    final showSync = useLive && ref.watch(serverPosSyncEnabledProvider);
    final allReceipts = salesState.salesHistory;
    final dateReceipts = allReceipts
        .where((r) => _dateFilter.matches(r.createdAt))
        .toList();
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final showDeliveryFilter =
        ref.watch(shopBusinessConfigProvider).features.depositDelivery ||
        allReceipts.any((r) => r.hasDelivery);
    final showUnsyncedFilter = showSync && salesState.unsyncedCount > 0;
    final effectiveFilter =
        (_quickFilter == _ReceiptQuickFilter.pendingDelivery &&
                !showDeliveryFilter) ||
            (_quickFilter == _ReceiptQuickFilter.unsynced &&
                !showUnsyncedFilter)
        ? _ReceiptQuickFilter.all
        : _quickFilter;
    final filterCounts = <_ReceiptQuickFilter, int>{
      _ReceiptQuickFilter.all: dateReceipts.length,
      _ReceiptQuickFilter.completed: dateReceipts
          .where((r) => r.status == SaleStatus.completed)
          .length,
      _ReceiptQuickFilter.refunded: dateReceipts
          .where((r) => r.status == SaleStatus.refunded)
          .length,
      _ReceiptQuickFilter.voided: dateReceipts
          .where((r) => r.status == SaleStatus.voided)
          .length,
      _ReceiptQuickFilter.pendingDelivery: dateReceipts
          .where((r) => r.isDeliveryPending)
          .length,
      _ReceiptQuickFilter.unsynced: dateReceipts
          .where((r) => r.syncStatus != SyncStatus.synced)
          .length,
    };
    final q = _search.trim().toLowerCase();
    final receipts = dateReceipts.where((r) {
      switch (effectiveFilter) {
        case _ReceiptQuickFilter.all:
          break;
        case _ReceiptQuickFilter.completed:
          if (r.status != SaleStatus.completed) return false;
        case _ReceiptQuickFilter.refunded:
          if (r.status != SaleStatus.refunded) return false;
        case _ReceiptQuickFilter.voided:
          if (r.status != SaleStatus.voided) return false;
        case _ReceiptQuickFilter.pendingDelivery:
          if (!r.isDeliveryPending) return false;
        case _ReceiptQuickFilter.unsynced:
          if (r.syncStatus == SyncStatus.synced) return false;
      }
      if (q.isEmpty) return true;
      return r.invoiceNumber.toLowerCase().contains(q) ||
          (r.customerName?.toLowerCase().contains(q) ?? false) ||
          r.cashierName.toLowerCase().contains(q) ||
          r.items.any((i) => i.productName.toLowerCase().contains(q));
    }).toList();
    final completedTotal = receipts
        .where((r) => r.status == SaleStatus.completed)
        .fold<int>(0, (sum, r) => sum + r.totalAmount);
    final voidRefundCount = receipts
        .where((r) => r.status != SaleStatus.completed)
        .length;
    final overallColor = syncHealthColor(salesState.overallStatus);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PosPageHeader(
                  icon: Icons.receipt_long_outlined,
                  title: 'အရောင်းပြေစာ မှတ်တမ်းများ',
                  subtitle: english
                      ? 'View receipts, reprint, void or refund'
                      : 'ပြေစာကြည့်ရှုခြင်း၊ Print ထုတ်ခြင်းနှင့် Void/Refund',
                  trailing: OutlinedButton.icon(
                    onPressed: _refreshing ? null : _refresh,
                    icon: _refreshing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 17),
                    label: const Text('ပြန်ဖတ်မည်'),
                  ),
                ),
                const SizedBox(height: 10),
                PosKpiStrip(
                  tiles: [
                    PosKpiTile(
                      icon: Icons.receipt_outlined,
                      label: english ? 'Receipts' : 'ပြေစာအရေအတွက်',
                      value: '${receipts.length}',
                    ),
                    PosKpiTile(
                      icon: Icons.payments_outlined,
                      label: english ? 'Completed Sales' : 'ပြီးစီးအရောင်း',
                      value: formatMmk(completedTotal),
                      accentColor: PosColors.success,
                    ),
                    if (voidRefundCount > 0)
                      PosKpiTile(
                        icon: Icons.undo_rounded,
                        label: english ? 'Void / Refund' : 'Void / Refund',
                        value: '$voidRefundCount',
                        accentColor: PosColors.danger,
                      ),
                  ],
                ),
                if (showSync) ...[
                  const SizedBox(height: 10),
                  Container(
                    key: const Key('history_sync_summary_banner'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: overallColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: overallColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              salesState.needsAttentionCount > 0
                                  ? Icons.error_outline
                                  : salesState.pendingSyncCount > 0
                                  ? Icons.cloud_upload_outlined
                                  : Icons.cloud_done_outlined,
                              size: 18,
                              color: overallColor,
                            ),
                            Text(
                              'Sync ပြီး: ${salesState.syncedCount} • စောင့်ဆိုင်း: ${salesState.pendingSyncCount} • သတိပြုရန်: ${salesState.needsAttentionCount}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              key: const Key('history_sync_details_button'),
                              onPressed: () => showSyncStatusDialog(context),
                              child: const Text('အသေးစိတ်'),
                            ),
                            if (useLive && salesState.unsyncedCount > 0)
                              FilledButton.tonalIcon(
                                key: const Key('history_sync_now_button'),
                                onPressed: salesState.isSyncing
                                    ? null
                                    : () => _syncNow(salesState),
                                icon: const Icon(Icons.sync, size: 16),
                                label: Text(
                                  salesState.isSyncing
                                      ? 'Sync...'
                                      : 'Sync လုပ်မည်',
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('sales_history_search_field'),
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: english
                              ? 'Search invoice #, customer, or item...'
                              : 'ပြေစာနံပါတ်၊ ဖောက်သည် သို့မဟုတ် ပစ္စည်းရှာရန်...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _search.isNotEmpty
                              ? IconButton(
                                  tooltip: english ? 'Clear' : 'ရှင်းမည်',
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _search = '');
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                )
                              : null,
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _ReceiptFilterDropdown(
                      value: effectiveFilter,
                      counts: filterCounts,
                      english: english,
                      showDeliveryFilter: showDeliveryFilter,
                      showUnsyncedFilter: showUnsyncedFilter,
                      onChanged: (next) => setState(() => _quickFilter = next),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DateFilterBar(
                  keyPrefix: 'history_date',
                  value: _dateFilter,
                  onChanged: (next) => setState(() => _dateFilter = next),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: PosColors.border),
          Expanded(
            child: receipts.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 80),
                      const Icon(
                        Icons.receipt_long_outlined,
                        size: 52,
                        color: Color(0xFF94A3B8),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _dateFilter.isActive
                            ? 'ရွေးထားသော ရက်အတွင်း အရောင်းပြေစာ မရှိပါ။'
                            : 'ပြီးစီးထားသော အရောင်းပြေစာ မရှိသေးပါ။',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          color: PosColors.textSecondary,
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: receipts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final receipt = receipts[index];
                      final isIssue =
                          receipt.status != SaleStatus.completed ||
                          (showSync &&
                              receipt.syncStatus == SyncStatus.needsAttention);
                      final accent = isIssue
                          ? PosColors.danger
                          : (showSync &&
                                receipt.syncStatus == SyncStatus.pending)
                          ? PosColors.warning
                          : PosColors.primary;

                      return Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isIssue
                                ? PosColors.danger.withValues(alpha: 0.35)
                                : PosColors.border,
                          ),
                          boxShadow: PosShadows.subtle,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: Key('history_receipt_${receipt.invoiceNumber}'),
                            onTap: () => _openReceipt(receipt),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(width: 3.5, color: accent),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        12,
                                        10,
                                        12,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: accent == PosColors.primary
                                                  ? PosColors.primaryLight
                                                  : accent.withValues(
                                                      alpha: 0.12,
                                                    ),
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                            ),
                                            child: Icon(
                                              isIssue
                                                  ? Icons.receipt_outlined
                                                  : Icons.receipt_long_outlined,
                                              color: accent == PosColors.primary
                                                  ? PosColors.primaryDark
                                                  : accent,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 11),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      receipt.invoiceNumber,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 14,
                                                        color: PosColors
                                                            .textPrimary,
                                                      ),
                                                    ),
                                                    if (showSync)
                                                      SyncStatusBadge(
                                                        status:
                                                            receipt.syncStatus,
                                                      ),
                                                    if (receipt.status !=
                                                        SaleStatus.completed)
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 6,
                                                              vertical: 2,
                                                            ),
                                                        decoration:
                                                            BoxDecoration(
                                                              color: PosColors
                                                                  .danger
                                                                  .withValues(
                                                                    alpha: 0.12,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    6,
                                                                  ),
                                                            ),
                                                        child: Text(
                                                          receipt.status.label,
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 10,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                color: PosColors
                                                                    .danger,
                                                              ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  '${formatDateTime(receipt.createdAt)} • ${receipt.items.length} မျိုး • ${receipt.cashierName}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color:
                                                        PosColors.textSecondary,
                                                  ),
                                                ),
                                                if (showSync &&
                                                    receipt.syncError != null &&
                                                    receipt
                                                        .syncError!
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    receipt.syncError!,
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: PosColors.danger,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                formatMmk(receipt.totalAmount),
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      receipt.status !=
                                                          SaleStatus.completed
                                                      ? PosColors.danger
                                                      : PosColors.primaryDark,
                                                ),
                                              ),
                                              Container(
                                                margin: const EdgeInsets.only(
                                                  top: 3,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: PosColors.surfaceMuted,
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  receipt.priceTier.label,
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        PosColors.textSecondary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            size: 20,
                                            color: PosColors.textMuted,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptFilterDropdown extends StatelessWidget {
  const _ReceiptFilterDropdown({
    required this.value,
    required this.counts,
    required this.english,
    required this.showDeliveryFilter,
    required this.showUnsyncedFilter,
    required this.onChanged,
  });

  final _ReceiptQuickFilter value;
  final Map<_ReceiptQuickFilter, int> counts;
  final bool english;
  final bool showDeliveryFilter;
  final bool showUnsyncedFilter;
  final ValueChanged<_ReceiptQuickFilter> onChanged;

  String _label(_ReceiptQuickFilter filter) {
    switch (filter) {
      case _ReceiptQuickFilter.all:
        return english ? 'All' : 'အားလုံး';
      case _ReceiptQuickFilter.completed:
        return english ? 'Completed' : 'ပြီးစီး';
      case _ReceiptQuickFilter.refunded:
        return english ? 'Refunded' : 'ငွေပြန်အမ်း';
      case _ReceiptQuickFilter.voided:
        return english ? 'Voided' : 'ပယ်ဖျက်';
      case _ReceiptQuickFilter.pendingDelivery:
        return english ? 'Pending Delivery' : 'ပို့ရန်ကျန်';
      case _ReceiptQuickFilter.unsynced:
        return english ? 'Unsynced' : 'Sync ကျန်';
    }
  }

  IconData _icon(_ReceiptQuickFilter filter) {
    switch (filter) {
      case _ReceiptQuickFilter.all:
        return Icons.filter_list_rounded;
      case _ReceiptQuickFilter.completed:
        return Icons.check_circle_outline_rounded;
      case _ReceiptQuickFilter.refunded:
        return Icons.undo_rounded;
      case _ReceiptQuickFilter.voided:
        return Icons.cancel_outlined;
      case _ReceiptQuickFilter.pendingDelivery:
        return Icons.local_shipping_outlined;
      case _ReceiptQuickFilter.unsynced:
        return Icons.cloud_upload_outlined;
    }
  }

  Color _accent(_ReceiptQuickFilter filter) {
    switch (filter) {
      case _ReceiptQuickFilter.all:
        return PosColors.textSecondary;
      case _ReceiptQuickFilter.completed:
        return PosColors.success;
      case _ReceiptQuickFilter.refunded:
        return PosColors.warning;
      case _ReceiptQuickFilter.voided:
        return PosColors.danger;
      case _ReceiptQuickFilter.pendingDelivery:
        return PosColors.primary;
      case _ReceiptQuickFilter.unsynced:
        return PosColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isActive = value != _ReceiptQuickFilter.all;
    final accent = isActive ? _accent(value) : PosColors.primary;
    final activeCount = counts[value] ?? 0;

    final options = <_ReceiptQuickFilter>[
      _ReceiptQuickFilter.all,
      _ReceiptQuickFilter.completed,
      _ReceiptQuickFilter.refunded,
      _ReceiptQuickFilter.voided,
      if (showDeliveryFilter) _ReceiptQuickFilter.pendingDelivery,
      if (showUnsyncedFilter) _ReceiptQuickFilter.unsynced,
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<_ReceiptQuickFilter>(
          key: const Key('sales_history_filter_dropdown'),
          initialValue: value,
          tooltip: english ? 'Filter receipts' : 'ပြေစာ စစ်ထုတ်ရန်',
          offset: const Offset(0, 44),
          elevation: 4,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: PosColors.border),
          ),
          onSelected: onChanged,
          itemBuilder: (_) => [
            for (final option in options)
              PopupMenuItem<_ReceiptQuickFilter>(
                value: option,
                height: 44,
                child: Row(
                  children: [
                    Icon(_icon(option), size: 18, color: _accent(option)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _label(option),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: option == value
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: option == value
                            ? _accent(option).withValues(alpha: 0.14)
                            : PosColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${counts[option] ?? 0}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: option == value
                              ? _accent(option)
                              : PosColors.textSecondary,
                        ),
                      ),
                    ),
                    if (option == value) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: _accent(option),
                      ),
                    ],
                  ],
                ),
              ),
          ],
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: isActive
                  ? accent.withValues(alpha: 0.1)
                  : PosColors.surfaceMuted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive
                    ? accent.withValues(alpha: 0.45)
                    : PosColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _icon(value),
                  size: 17,
                  color: isActive ? accent : PosColors.textSecondary,
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 105),
                  child: Text(
                    _label(value),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isActive ? accent : PosColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? accent.withValues(alpha: 0.18)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$activeCount',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isActive ? accent : PosColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: isActive ? accent : PosColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (isActive) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: english ? 'Reset filter' : 'အားလုံးပြန်ပြမည်',
            child: InkWell(
              key: const Key('sales_history_filter_reset'),
              onTap: () => onChanged(_ReceiptQuickFilter.all),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: PosColors.surfaceMuted,
                  shape: BoxShape.circle,
                  border: Border.all(color: PosColors.border),
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: PosColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
