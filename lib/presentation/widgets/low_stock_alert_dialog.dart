import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/inventory_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/inventory_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

Future<void> showLowStockAlertDialog(
  BuildContext context, {
  VoidCallback? onGoToInventory,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => LowStockAlertDialog(onGoToInventory: onGoToInventory),
  );
}

class LowStockAlertDialog extends ConsumerWidget {
  const LowStockAlertDialog({super.key, this.onGoToInventory});

  final VoidCallback? onGoToInventory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lowStocks = ref.watch(
      inventoryNotifierProvider.select((s) => s.lowStockItems),
    );
    final canManage = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canManageCatalogAndStock ?? false,
      ),
    );

    final outOfStockCount = lowStocks.where((i) => i.isOutOfStock).length;
    final lowOnlyCount = lowStocks.length - outOfStockCount;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 600),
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
                      color: PosColors.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.warning_amber_rounded,
                      color: PosColors.warning,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Stock နည်းနေသော သတိပေးချက်',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'ကုန်ပြီ: $outOfStockCount • နည်းနေသည်: $lowOnlyCount',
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
              const SizedBox(height: 14),
              if (lowStocks.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Stock နည်းနေသော ပစ္စည်း မရှိပါ။',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: PosColors.textSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: lowStocks.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = lowStocks[index];
                      return _LowStockAlertTile(item: item);
                    },
                  ),
                ),
              if (canManage && onGoToInventory != null) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('alert_open_inventory_button'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    onGoToInventory!();
                  },
                  icon: const Icon(Icons.inventory_2_outlined, size: 18),
                  label: const Text('Stock စာရင်းသို့ သွားမည်'),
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

class _LowStockAlertTile extends StatelessWidget {
  const _LowStockAlertTile({required this.item});

  final LowStockItem item;

  @override
  Widget build(BuildContext context) {
    final isOut = item.isOutOfStock;
    final color = isOut ? PosColors.danger : PosColors.warning;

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
            isOut ? Icons.error_outline : Icons.warning_amber_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${item.sku} • သတိပေးအဆင့်: ${formatQty(item.lowStockThreshold)} ${item.baseUnitName}',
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
              isOut
                  ? 'ကုန်ပြီ (0)'
                  : 'ကျန် ${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
              style: TextStyle(
                fontSize: 12,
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
