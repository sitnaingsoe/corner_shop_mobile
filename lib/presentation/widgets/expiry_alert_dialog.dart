import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/inventory_entities.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../providers/auth_provider.dart';
import '../providers/inventory_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

Future<void> showExpiryAlertDialog(
  BuildContext context, {
  VoidCallback? onGoToInventory,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ExpiryAlertDialog(onGoToInventory: onGoToInventory),
  );
}

class ExpiryAlertDialog extends ConsumerWidget {
  const ExpiryAlertDialog({super.key, this.onGoToInventory});

  final VoidCallback? onGoToInventory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final expiringItems = ref.watch(
      inventoryNotifierProvider.select((s) => s.expiringItems),
    );
    final withinDays = ref.watch(
      inventoryNotifierProvider.select((s) => s.expiryAlertDays),
    );
    final canManage = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canManageCatalogAndStock ?? false,
      ),
    );

    final now = DateTime.now();
    final expiredCount = expiringItems.where((i) => i.isExpired(now: now)).length;
    final soonCount = expiringItems.length - expiredCount;
    final headerColor = expiredCount > 0 ? PosColors.danger : PosColors.warning;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: headerColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.event_busy_outlined,
                      color: headerColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english
                              ? 'Expiry Date Alerts'
                              : 'သက်တမ်းကုန်ခါနီး သတိပေးချက်',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          english
                              ? 'Expired: $expiredCount • Expiring soon: $soonCount'
                              : 'သက်တမ်းကုန်ပြီး: $expiredCount • ကုန်ခါနီး: $soonCount',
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
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final days in [7, 30, 90])
                    ChoiceChip(
                      key: Key('expiry_window_${days}d'),
                      visualDensity: VisualDensity.compact,
                      selected: withinDays == days,
                      selectedColor: PosColors.primaryLight,
                      label: Text(
                        english ? 'Within ${days}d' : '$days ရက်အတွင်း',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onSelected: (_) => ref
                          .read(inventoryNotifierProvider.notifier)
                          .setExpiryAlertDays(days),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (expiringItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    english
                        ? 'No items expiring within $withinDays days.'
                        : '$withinDays ရက်အတွင်း သက်တမ်းကုန်မည့် ပစ္စည်း မရှိပါ။',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: PosColors.textSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: expiringItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = expiringItems[index];
                      return _ExpiringStockTile(
                        item: item,
                        now: now,
                        english: english,
                      );
                    },
                  ),
                ),
              if (canManage && onGoToInventory != null) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('expiry_alert_open_inventory_button'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    onGoToInventory!();
                  },
                  icon: const Icon(Icons.inventory_2_outlined, size: 18),
                  label: Text(
                    english ? 'Go to Stock' : 'Stock စာရင်းသို့ သွားမည်',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: PosColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 13),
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

class _ExpiringStockTile extends StatelessWidget {
  const _ExpiringStockTile({
    required this.item,
    required this.now,
    required this.english,
  });

  final ExpiringStockItem item;
  final DateTime now;
  final bool english;

  String _formatDate(DateTime d) {
    final local = d.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final days = item.daysUntilExpiry(now: now);
    final expired = days < 0;
    final today = days == 0;
    final urgent = days <= 7;
    final color = (expired || today)
        ? PosColors.danger
        : urgent
        ? PosColors.warning
        : PosColors.primaryDark;

    final String statusLabel;
    if (expired) {
      statusLabel = english
          ? 'Expired (${days.abs()}d ago)'
          : 'ကုန်ပြီး (${days.abs()} ရက်ကျော်)';
    } else if (today) {
      statusLabel = english ? 'Expires today' : 'ယနေ့ကုန်မည်';
    } else {
      statusLabel = english ? '${days}d left' : '$days ရက်ကျန်';
    }

    final refSuffix =
        item.sourceRef != null && item.sourceRef!.trim().isNotEmpty
        ? ' • ${item.sourceRef}'
        : '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            expired ? Icons.error_outline : Icons.schedule_outlined,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${item.sku} • EXP: ${_formatDate(item.expiryDate)} • ${formatQty(item.qtyRemaining)} ${item.baseUnitName}$refSuffix',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
