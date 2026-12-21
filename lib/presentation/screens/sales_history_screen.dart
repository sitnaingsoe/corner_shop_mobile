import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/sale_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/di_providers.dart';
import '../providers/sales_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import '../widgets/date_filter_bar.dart';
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
    final receipts = _syncFilter == null
        ? dateReceipts
        : dateReceipts.where((r) => r.syncStatus == _syncFilter).toList();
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
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'အရောင်းပြေစာ မှတ်တမ်းများ',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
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
                      return InkWell(
                        key: Key('history_receipt_${receipt.invoiceNumber}'),
                        onTap: () => _openReceipt(receipt),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color:
                                  showSync &&
                                      receipt.syncStatus ==
                                          SyncStatus.needsAttention
                                  ? PosColors.danger.withValues(alpha: 0.45)
                                  : PosColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              const CircleAvatar(
                                backgroundColor: PosColors.primaryLight,
                                child: Icon(
                                  Icons.receipt_long_outlined,
                                  color: PosColors.primary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          receipt.invoiceNumber,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                            color: PosColors.textPrimary,
                                          ),
                                        ),
                                        if (showSync)
                                          SyncStatusBadge(
                                            status: receipt.syncStatus,
                                          ),
                                        if (receipt.status !=
                                            SaleStatus.completed)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: PosColors.danger
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              receipt.status.label,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: PosColors.danger,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${formatDateTime(receipt.createdAt)} • ${receipt.items.length} မျိုး • ${receipt.cashierName}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: PosColors.textSecondary,
                                      ),
                                    ),
                                    if (showSync &&
                                        receipt.syncError != null &&
                                        receipt.syncError!.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        receipt.syncError!,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: PosColors.danger,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatMmk(receipt.totalAmount),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: PosColors.primary,
                                    ),
                                  ),
                                  Text(
                                    receipt.priceTier.label,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: PosColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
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
