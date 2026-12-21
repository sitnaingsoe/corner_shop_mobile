import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../providers/cart_provider.dart';
import '../providers/catalog_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

Future<Product?> showVariantPickerDialog(
  BuildContext context, {
  required ProductGroup group,
  required PriceTier priceTier,
  required bool allowNegativeStock,
}) {
  return showDialog<Product>(
    context: context,
    builder: (_) => VariantPickerDialog(
      group: group,
      priceTier: priceTier,
      allowNegativeStock: allowNegativeStock,
    ),
  );
}

class VariantPickerDialog extends ConsumerStatefulWidget {
  const VariantPickerDialog({
    super.key,
    required this.group,
    required this.priceTier,
    required this.allowNegativeStock,
  });

  final ProductGroup group;
  final PriceTier priceTier;
  final bool allowNegativeStock;

  @override
  ConsumerState<VariantPickerDialog> createState() =>
      _VariantPickerDialogState();
}

class _VariantPickerDialogState extends ConsumerState<VariantPickerDialog> {
  String? _selectedColor;
  String? _selectedSize;
  String? _selectedFlavor;

  @override
  Widget build(BuildContext context) {
    final cartLines = ref.watch(cartNotifierProvider.select((s) => s.cart));
    final cartQtyByProductId = <String, double>{};
    for (final line in cartLines) {
      cartQtyByProductId[line.product.id] =
          (cartQtyByProductId[line.product.id] ?? 0) + line.baseQty;
    }
    final cartNotifier = ref.read(cartNotifierProvider.notifier);

    final colors = widget.group.variants
        .map((v) => v.variant?.color?.trim() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();
    final sizes = widget.group.variants
        .map((v) => v.variant?.size?.trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    final flavors = widget.group.variants
        .map((v) => v.variant?.flavor?.trim() ?? '')
        .where((f) => f.isNotEmpty)
        .toSet()
        .toList();

    final visibleVariants = widget.group.variants.where((v) {
      if (_selectedColor != null &&
          v.variant?.color?.trim() != _selectedColor) {
        return false;
      }
      if (_selectedSize != null && v.variant?.size?.trim() != _selectedSize) {
        return false;
      }
      if (_selectedFlavor != null &&
          v.variant?.flavor?.trim() != _selectedFlavor) {
        return false;
      }
      return true;
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.group.displayName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        Text(
                          'Variant ရွေးချယ်ပါ (${widget.group.variants.length} မျိုး)',
                          style: const TextStyle(
                            fontSize: 12.5,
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
              if (colors.length > 1 ||
                  sizes.length > 1 ||
                  flavors.length > 1) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (colors.length > 1)
                      for (final c in colors)
                        ChoiceChip(
                          label: Text('အရောင်: $c'),
                          selected: _selectedColor == c,
                          onSelected: (sel) =>
                              setState(() => _selectedColor = sel ? c : null),
                        ),
                    if (sizes.length > 1)
                      for (final s in sizes)
                        ChoiceChip(
                          label: Text('ဆိုဒ်: $s'),
                          selected: _selectedSize == s,
                          onSelected: (sel) =>
                              setState(() => _selectedSize = sel ? s : null),
                        ),
                    if (flavors.length > 1)
                      for (final f in flavors)
                        ChoiceChip(
                          label: Text('အရသာ: $f'),
                          selected: _selectedFlavor == f,
                          onSelected: (sel) =>
                              setState(() => _selectedFlavor = sel ? f : null),
                        ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: visibleVariants.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final variant = visibleVariants[index];
                    final remaining = cartNotifier.remainingBaseStock(variant);
                    final isOutOfStock =
                        variant.trackInventory &&
                        !widget.allowNegativeStock &&
                        remaining <= 0;
                    final price = variant.defaultUnit.priceFor(
                      widget.priceTier,
                    );
                    final label = variant.variantLabel.isNotEmpty
                        ? variant.variantLabel
                        : variant.name;
                    final inCartQty = cartQtyByProductId[variant.id] ?? 0;
                    final inCart = inCartQty > 0;

                    return InkWell(
                      key: Key('variant_option_${variant.sku}'),
                      onTap: isOutOfStock
                          ? null
                          : () {
                              if (inCart) {
                                cartNotifier.removeProduct(variant);
                                return;
                              }
                              Navigator.of(context).pop(variant);
                            },
                      borderRadius: BorderRadius.circular(14),
                      child: Opacity(
                        opacity: isOutOfStock ? 0.5 : 1,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: inCart
                                ? PosColors.primaryLight.withValues(alpha: 0.45)
                                : PosColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: inCart
                                  ? PosColors.primary
                                  : PosColors.border,
                              width: inCart ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      label,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'SKU: ${variant.sku}'
                                      '${variant.barcodes.isNotEmpty ? ' • Barcode: ${variant.barcodes.join(', ')}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: PosColors.textSecondary,
                                      ),
                                    ),
                                    if (inCart) ...[
                                      const SizedBox(height: 5),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: PosColors.primary,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.check_rounded,
                                              size: 12,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              'ဈေးခြင်းထဲမှာ ${formatQty(inCartQty)} ${variant.baseUnitName}',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatMmk(price),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: PosColors.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isOutOfStock
                                        ? 'ကုန်ပြီ'
                                        : 'ကျန် ${formatQty(remaining)} ${variant.baseUnitName}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: isOutOfStock
                                          ? PosColors.danger
                                          : PosColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
