// ignore_for_file: unused_import

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/sale_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/sales_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

Future<void> showSyncStatusDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (_) => const SyncStatusDialog(),
  );
}

Color syncHealthColor(SyncHealthStatus status) {
  return switch (status) {
    SyncHealthStatus.synced => PosColors.success,
    SyncHealthStatus.syncing => PosColors.primary,
    SyncHealthStatus.waiting => PosColors.warning,
    SyncHealthStatus.needsAttention => PosColors.danger,
  };
}

Color syncStatusColor(SyncStatus status) {
  return switch (status) {
    SyncStatus.synced => PosColors.success,
    SyncStatus.pending => PosColors.warning,
    SyncStatus.needsAttention => PosColors.danger,
  };
}

IconData syncStatusIcon(SyncStatus status) {
  return switch (status) {
    SyncStatus.synced => Icons.cloud_done_outlined,
    SyncStatus.pending => Icons.cloud_upload_outlined,
    SyncStatus.needsAttention => Icons.error_outline,
  };
}

class SyncStatusPill extends ConsumerWidget {
  const SyncStatusPill({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salesState = ref.watch(salesNotifierProvider);
    final status = salesState.overallStatus;
    final color = syncHealthColor(status);

    final labelText = switch (status) {
      SyncHealthStatus.syncing => 'Sync...',
      SyncHealthStatus.needsAttention =>
        'သတိပြုရန် (${salesState.needsAttentionCount})',
      SyncHealthStatus.waiting =>
        'စောင့်ဆိုင်း (${salesState.pendingSyncCount})',
      SyncHealthStatus.synced => 'Sync ပြီး',
    };

    return Tooltip(
      message: 'Sync အခြေအနေ: ${status.label}',
      child: InkWell(
        key: const Key('sync_status_pill'),
        onTap: () => showSyncStatusDialog(context),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (status == SyncHealthStatus.syncing)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(
                  switch (status) {
                    SyncHealthStatus.synced => Icons.cloud_done_outlined,
                    SyncHealthStatus.waiting => Icons.cloud_upload_outlined,
                    SyncHealthStatus.needsAttention => Icons.error_outline,
                    SyncHealthStatus.syncing => Icons.sync,
                  },
                  size: 15,
                  color: color,
                ),
              if (!compact || salesState.unsyncedCount > 0) ...[
                const SizedBox(width: 4),
                Text(
                  compact && salesState.unsyncedCount > 0
                      ? '${salesState.unsyncedCount}'
                      : labelText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({super.key, required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final color = syncStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(syncStatusIcon(status), size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class SyncStatusDialog extends ConsumerWidget {
  const SyncStatusDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salesState = ref.watch(salesNotifierProvider);
    final salesNotifier = ref.read(salesNotifierProvider.notifier);
    final status = salesState.overallStatus;
    final color = syncHealthColor(status);

    final attentionItems = salesState.attentionReceipts;
    final waitingItems = salesState.pendingReceipts;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      status == SyncHealthStatus.needsAttention
                          ? Icons.error_outline
                          : status == SyncHealthStatus.waiting
                          ? Icons.cloud_upload_outlined
                          : Icons.cloud_done_outlined,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Offline Sync အခြေအနေ: ${status.label}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          salesState.isOnline
                              ? 'Live Server ချိတ်ဆက်ထားပြီး အလိုအလျောက် Sync ဖွင့်ထားသည်'
                              : 'အင်တာနက် ပြတ်တောက်နေသည် — ပြန်ချိတ်မိသည်နှင့် အလိုအလျောက် Sync လုပ်ပါမည်',
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _SyncMetricBox(
                            label: 'Sync ပြီး',
                            count: salesState.syncedCount,
                            color: PosColors.success,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SyncMetricBox(
                            label: 'Sync စောင့်ဆိုင်း',
                            count: salesState.pendingSyncCount,
                            color: PosColors.warning,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SyncMetricBox(
                            label: 'သတိပြုရန်',
                            count: salesState.needsAttentionCount,
                            color: PosColors.danger,
                          ),
                        ),
                      ],
                    ),
                    if (salesState.lastSyncedAt != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'နောက်ဆုံး Sync လုပ်ချိန်: ${formatDateTime(salesState.lastSyncedAt!)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                    ],
                    if (salesState.lastSyncError != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PosColors.danger.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          salesState.lastSyncError!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (attentionItems.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'သတိပြုရန် ဘောင်ချာများ (${attentionItems.length})',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.danger,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...attentionItems.map(
                        (r) => _SyncReceiptTile(receipt: r),
                      ),
                    ],
                    if (waitingItems.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Sync စောင့်ဆိုင်းနေသော ဘောင်ချာများ (${waitingItems.length})',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.warning,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...waitingItems.map((r) => _SyncReceiptTile(receipt: r)),
                    ],
                    if (attentionItems.isEmpty && waitingItems.isEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: PosColors.success.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              color: PosColors.success,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'ဘောင်ချာအားလုံး Sync ပြီးစီးနေပါသည်။',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('ပိတ်မည်'),
                  ),
                  FilledButton.icon(
                      key: const Key('sync_now_button'),
                      onPressed: salesState.isSyncing
                          ? null
                          : () async {
                              final includeAttention =
                                  salesState.needsAttentionCount > 0;
                              final synced = await salesNotifier
                                  .syncPendingSales(
                                    includeNeedsAttention: includeAttention,
                                  );
                              if (!context.mounted) return;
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
                            },
                      icon: const Icon(Icons.sync, size: 18),
                      label: Text(
                        salesState.isSyncing
                            ? 'Sync လုပ်နေသည်...'
                            : salesState.needsAttentionCount > 0
                            ? 'ထပ်မံ Sync စမ်းမည်'
                            : 'ယခု Sync လုပ်မည်',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncMetricBox extends StatelessWidget {
  const _SyncMetricBox({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: PosColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncReceiptTile extends StatelessWidget {
  const _SyncReceiptTile({required this.receipt});

  final SaleReceipt receipt;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  receipt.invoiceNumber,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              SyncStatusBadge(status: receipt.syncStatus),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${formatDateTime(receipt.createdAt)} • ${formatMmk(receipt.totalAmount)}',
            style: const TextStyle(
              fontSize: 11.5,
              color: PosColors.textSecondary,
            ),
          ),
          if (receipt.syncError != null && receipt.syncError!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              receipt.syncError!,
              style: const TextStyle(
                fontSize: 12,
                color: PosColors.danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
