import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/product_entities.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../providers/catalog_provider.dart';
import '../providers/inventory_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

/// Persistent reminder banner shown when one or more products had a cost price
/// change and need their selling prices reviewed/updated.
class PriceReviewReminderBanner extends ConsumerWidget {
  const PriceReviewReminderBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final items = ref.watch(
      catalogNotifierProvider.select((s) => s.priceReviewList),
    );
    if (items.isEmpty) return const SizedBox.shrink();

    final hasLossRisk = items.any(
      (e) => e.product.defaultUnit.retailPrice <= e.review.newCostPrice,
    );
    final accent = hasLossRisk ? PosColors.danger : PosColors.warning;
    final previewNames = items
        .take(2)
        .map((e) => e.product.name)
        .join(', ');
    final extraCount = items.length - 2;
    final subtitle = extraCount > 0
        ? '$previewNames +$extraCount'
        : previewNames;

    return Container(
      key: const Key('price_review_reminder_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.price_change_outlined,
              size: 20,
              color: accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  english
                      ? 'Review selling prices (${items.length})'
                      : 'ရောင်းဈေးပြန်စစ်ရန် (${items.length} မျိုး)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('open_price_review_button'),
            onPressed: () => showPriceReviewDialog(context),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              english ? 'Edit Price' : 'ရောင်းဈေးပြင်မည်',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showPriceReviewDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const PriceReviewDialog(),
  );
}

class PriceReviewDialog extends ConsumerStatefulWidget {
  const PriceReviewDialog({super.key});

  @override
  ConsumerState<PriceReviewDialog> createState() => _PriceReviewDialogState();
}

class _PriceReviewDialogState extends ConsumerState<PriceReviewDialog> {
  final Map<String, TextEditingController> _retailCtrls = {};
  final Map<String, TextEditingController> _wholesaleCtrls = {};
  final Set<String> _savingIds = {};
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void dispose() {
    for (final c in _retailCtrls.values) {
      c.dispose();
    }
    for (final c in _wholesaleCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _retailCtrlFor(Product p) {
    return _retailCtrls.putIfAbsent(
      p.id,
      () => TextEditingController(text: p.defaultUnit.retailPrice.toString()),
    );
  }

  TextEditingController _wholesaleCtrlFor(Product p) {
    return _wholesaleCtrls.putIfAbsent(
      p.id,
      () => TextEditingController(
        text: p.defaultUnit.wholesalePrice.toString(),
      ),
    );
  }

  int _roundTo50(num raw) {
    if (raw <= 0) return 0;
    return ((raw / 50).round() * 50).clamp(50, 999999999);
  }

  Future<void> _savePrice(Product product) async {
    final retail = int.tryParse(_retailCtrlFor(product).text.trim()) ?? -1;
    final wholesale =
        int.tryParse(_wholesaleCtrlFor(product).text.trim()) ?? retail;
    if (retail <= 0) {
      setState(() {
        _feedback = '${product.name} လက်လီရောင်းဈေး 0 ထက် ကြီးရပါမည်။';
        _feedbackIsError = true;
      });
      return;
    }
    if (wholesale < 0) {
      setState(() {
        _feedback = '${product.name} လက်ကားဈေး 0 ထက် မနည်းရပါ။';
        _feedbackIsError = true;
      });
      return;
    }

    setState(() {
      _savingIds.add(product.id);
      _feedback = null;
    });

    final oldRetail = product.defaultUnit.retailPrice;
    final extraUnits = product.units.where((u) => !u.isBase).map((u) {
      // If packaging unit price matched oldRetail * conversion, scale it cleanly.
      final wasAutoScaled =
          oldRetail > 0 && u.retailPrice == (oldRetail * u.conversionToBase).round();
      return PackagingUnitInput(
        id: u.id,
        unitName: u.unitName,
        conversionToBase: u.conversionToBase,
        retailPrice: wasAutoScaled
            ? (retail * u.conversionToBase).round()
            : u.retailPrice,
        wholesalePrice: wasAutoScaled
            ? (wholesale * u.conversionToBase).round()
            : u.wholesalePrice,
      );
    }).toList();

    final err = await ref
        .read(inventoryNotifierProvider.notifier)
        .updateProduct(
          UpdateProductInput(
            productId: product.id,
            name: product.name,
            sku: product.sku,
            baseUnitName: product.baseUnitName,
            retailPrice: retail,
            wholesalePrice: wholesale,
            costPrice: product.costPrice,
            categoryId: product.categoryId,
            barcodes: product.barcodes,
            lowStockThreshold: product.lowStockThreshold,
            extraUnits: extraUnits,
            brand: product.brand,
            warrantyMonths: product.warrantyMonths,
            dimensions: product.dimensions,
          ),
        );

    if (!mounted) return;
    setState(() {
      _savingIds.remove(product.id);
      if (err != null) {
        _feedback = err;
        _feedbackIsError = true;
      } else {
        _feedback = '${product.name} ရောင်းဈေးကို ${formatMmk(retail)} သို့ ပြင်ဆင်ပြီးပါပြီ';
        _feedbackIsError = false;
      }
    });
  }

  Future<void> _dismissItem(String productId) async {
    await ref.read(catalogNotifierProvider.notifier).clearPriceReview(productId);
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final items = ref.watch(
      catalogNotifierProvider.select((s) => s.priceReviewList),
    );
    final isDark = PosColors.isDark(context);

    return Dialog(
      key: const Key('price_review_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surfaceOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
              decoration: BoxDecoration(
                color: PosColors.cardOf(context),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: PosColors.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.price_change_outlined,
                      color: PosColors.warning,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      english
                          ? 'Review Prices (${items.length})'
                          : 'ရောင်းဈေးပြင်ဆင်ရန် (${items.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            if (_feedback != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                color: (_feedbackIsError ? PosColors.danger : PosColors.success)
                    .withValues(alpha: 0.12),
                child: Text(
                  _feedback!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _feedbackIsError
                        ? PosColors.danger
                        : PosColors.success,
                  ),
                ),
              ),
            Flexible(
              child: items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: PosColors.success.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 28,
                              color: PosColors.success,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            english
                                ? 'All selling prices are up to date!'
                                : 'ရောင်းဈေးပြန်စစ်ရန် ပစ္စည်း မကျန်တော့ပါ!',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: PosColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final entry = items[index];
                        final p = entry.product;
                        final r = entry.review;
                        final retailCtrl = _retailCtrlFor(p);
                        final wholesaleCtrl = _wholesaleCtrlFor(p);
                        final enteredRetail =
                            int.tryParse(retailCtrl.text.trim()) ?? 0;
                        final profit = enteredRetail - r.newCostPrice;
                        final marginPct = enteredRetail > 0
                            ? (profit / enteredRetail) * 100
                            : 0.0;
                        final isLoss = enteredRetail <= r.newCostPrice;
                        final isSaving = _savingIds.contains(p.id);
                        final keepProfitPrice =
                            (p.defaultUnit.retailPrice + r.costDiff).clamp(
                              50,
                              999999999,
                            );

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: PosColors.cardOf(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isLoss
                                  ? PosColors.danger.withValues(alpha: 0.45)
                                  : PosColors.borderOf(context),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: PosColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (r.isIncrease
                                                  ? PosColors.warning
                                                  : PosColors.success)
                                              .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${formatMmk(r.previousCostPrice)} → ${formatMmk(r.newCostPrice)} (${r.isIncrease ? '+' : ''}${formatMmk(r.costDiff)})',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: r.isIncrease
                                            ? PosColors.warning
                                            : PosColors.success,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      key: Key('price_review_retail_${p.sku}'),
                                      controller: retailCtrl,
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => setState(() {}),
                                      decoration: InputDecoration(
                                        labelText: english
                                            ? 'Retail'
                                            : 'လက်လီဈေး',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      key: Key(
                                        'price_review_wholesale_${p.sku}',
                                      ),
                                      controller: wholesaleCtrl,
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => setState(() {}),
                                      decoration: InputDecoration(
                                        labelText: english
                                            ? 'Wholesale'
                                            : 'လက်ကားဈေး',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              // Quick margin presets
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (r.isIncrease)
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        english ? 'Keep profit' : 'မူရင်းအမြတ်',
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      onPressed: () {
                                        retailCtrl.text =
                                            keepProfitPrice.toString();
                                        setState(() {});
                                      },
                                    ),
                                  for (final pct in [15, 25, 35])
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        '+$pct%',
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      onPressed: () {
                                        final suggested = _roundTo50(
                                          r.newCostPrice * (1 + pct / 100),
                                        );
                                        retailCtrl.text = suggested.toString();
                                        setState(() {});
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      isLoss
                                          ? (english
                                                ? 'Loss risk! Profit: ${formatMmk(profit)}'
                                                : 'အရှုံးပေါ်နိုင်သည်! အမြတ်: ${formatMmk(profit)}')
                                          : (english
                                                ? 'Profit: +${formatMmk(profit)} (${marginPct.toStringAsFixed(0)}%)'
                                                : 'အမြတ်: +${formatMmk(profit)} (${marginPct.toStringAsFixed(0)}%)'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isLoss
                                            ? PosColors.danger
                                            : (isDark
                                                  ? PosColors.darkPrimary
                                                  : PosColors.primaryDark),
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    key: Key('price_review_dismiss_${p.sku}'),
                                    onPressed: isSaving
                                        ? null
                                        : () => _dismissItem(p.id),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: Text(
                                      english ? 'Keep' : 'မပြင်တော့ပါ',
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  FilledButton(
                                    key: Key('price_review_save_${p.sku}'),
                                    onPressed: isSaving
                                        ? null
                                        : () => _savePrice(p),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: PosColors.primary,
                                      foregroundColor: Colors.white,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: isSaving
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            english ? 'Save' : 'သိမ်းမည်',
                                          ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: PosColors.cardOf(context),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (items.isNotEmpty)
                    TextButton(
                      onPressed: () => ref
                          .read(catalogNotifierProvider.notifier)
                          .clearAllPriceReviews(),
                      child: Text(
                        english ? 'Dismiss all' : 'အားလုံးရှင်းမည်',
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  FilledButton.tonal(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(english ? 'Close' : 'ပိတ်မည်'),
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
