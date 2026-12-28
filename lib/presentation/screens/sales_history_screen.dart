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

class SalesHistoryView extends ConsumerStatefulWidget {
  const SalesHistoryView({super.key});

  @override
  ConsumerState<SalesHistoryView> createState() => _SalesHistoryViewState();
}

class _SalesHistoryViewState extends ConsumerState<SalesHistoryView> {
  bool _refreshing = false;
  SyncStatus? _syncFilter;
  SaleStatus? _statusFilter;
  String _search = '';
  DateFilterSelection _dateFilter = const DateFilterSelection.all();

  @override
  void initState() {
    super.initState();
    Future.microtask(_refresh);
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
    final q = _search.trim().toLowerCase();
    final receipts = dateReceipts.where((r) {
      if (_syncFilter != null && r.syncStatus != _syncFilter) return false;
      if (_statusFilter != null && r.status != _statusFilter) return false;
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      child: TextField(
                        key: const Key('sales_history_search_field'),
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: english
                              ? 'Search invoice #, customer, or item...'
                              : 'ပြေစာနံပါတ်၊ ဖောက်သည် သို့မဟုတ် ပစ္စည်းရှာရန်...',
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                        ),
                      ),
                    ),
                    ChoiceChip(
                      key: const Key('history_status_all'),
                      label: Text(english ? 'All' : 'အားလုံး'),
                      selected: _statusFilter == null,
                      onSelected: (_) => setState(() => _statusFilter = null),
                    ),
                    ChoiceChip(
                      key: const Key('history_status_completed'),
                      label: Text(english ? 'Completed' : 'ပြီးစီး'),
                      selected: _statusFilter == SaleStatus.completed,
                      onSelected: (_) =>
                          setState(() => _statusFilter = SaleStatus.completed),
                    ),
                    ChoiceChip(
                      key: const Key('history_status_refunded'),
                      label: Text(english ? 'Refunded' : 'ငွေပြန်အမ်း'),
                      selected: _statusFilter == SaleStatus.refunded,
                      onSelected: (_) =>
                          setState(() => _statusFilter = SaleStatus.refunded),
                    ),
                    ChoiceChip(
                      key: const Key('history_status_voided'),
                      label: Text(english ? 'Voided' : 'ပယ်ဖျက်'),
                      selected: _statusFilter == SaleStatus.voided,
                      onSelected: (_) =>
                          setState(() => _statusFilter = SaleStatus.voided),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DateFilterBar(
                  keyPrefix: 'history_date',
                  value: _dateFilter,
                  onChanged: (next) => setState(() => _dateFilter = next),
                ),
                if (showSync && salesState.unsyncedCount > 0) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text('အားလုံး (${allReceipts.length})'),
                          selected: _syncFilter == null,
                          onSelected: (_) => setState(() => _syncFilter = null),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          key: const Key('history_filter_pending'),
                          label: Text(
                            'Sync စောင့်ဆိုင်း (${salesState.pendingSyncCount})',
                          ),
                          selected: _syncFilter == SyncStatus.pending,
                          onSelected: (_) =>
                              setState(() => _syncFilter = SyncStatus.pending),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          key: const Key('history_filter_attention'),
                          label: Text(
                            'သတိပြုရန် (${salesState.needsAttentionCount})',
                          ),
                          selected: _syncFilter == SyncStatus.needsAttention,
                          onSelected: (_) => setState(
                            () => _syncFilter = SyncStatus.needsAttention,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          key: const Key('history_filter_synced'),
                          label: Text('Sync ပြီး (${salesState.syncedCount})'),
                          selected: _syncFilter == SyncStatus.synced,
                          onSelected: (_) =>
                              setState(() => _syncFilter = SyncStatus.synced),
                        ),
                      ],
                    ),
                  ),
                ],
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
