part of '../purchase_management_view.dart';

enum _PoFilter { all, open, received }

enum _PoViewMode { compact, detailed }

final ButtonStyle _compactOutlinedActionStyle = OutlinedButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
);

final ButtonStyle _compactTonalActionStyle = FilledButton.styleFrom(
  backgroundColor: PosColors.primaryLight,
  foregroundColor: PosColors.primaryDark,
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
);

final ButtonStyle _compactDangerActionStyle = FilledButton.styleFrom(
  backgroundColor: PosColors.danger,
  foregroundColor: Colors.white,
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
);

class _PurchaseEmptyState extends StatelessWidget {
  const _PurchaseEmptyState({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(
            color: PosColors.surfaceMuted,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 26, color: PosColors.textMuted),
        ),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: PosColors.textSecondary,
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: PosColors.textSecondary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: PosColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PoModalHeader extends StatelessWidget {
  const _PoModalHeader({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onClose,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final isDark = PosColors.isDark(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
      decoration: BoxDecoration(
        color: PosColors.cardOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: PosColors.primaryLightOf(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: isDark ? PosColors.darkPrimary : PosColors.primaryDark,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.textPrimary,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: tr('ပိတ်မည်'),
            icon: const Icon(Icons.close, color: PosColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _PoStepSection extends StatelessWidget {
  const _PoStepSection({
    required this.step,
    required this.title,
    required this.child,
  });

  final String step;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PosColors.cardOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: PosColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  step,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PoErrorBanner extends StatelessWidget {
  const _PoErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PosColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: PosColors.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: PosColors.danger,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PoSummaryChip extends StatelessWidget {
  const _PoSummaryChip({
    required this.label,
    required this.value,
    this.valueColor = PosColors.textPrimary,
    this.backgroundColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: backgroundColor ?? PosColors.surfaceMutedOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: PosColors.textSecondary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

IconData _paymentMethodIcon(PaymentMethod method) {
  return switch (method) {
    PaymentMethod.cash => Icons.payments_outlined,
    PaymentMethod.mobileWallet => Icons.account_balance_wallet_outlined,
    PaymentMethod.card => Icons.credit_card_outlined,
    PaymentMethod.bankTransfer => Icons.account_balance_outlined,
    PaymentMethod.credit => Icons.schedule_outlined,
  };
}

InputDecoration _poDropdownDecoration({
  required String labelText,
  Widget? prefixIcon,
  bool isDense = false,
  BuildContext? context,
}) {
  final fill = context != null ? PosColors.surfaceMutedOf(context) : null;
  final borderColor = context != null
      ? PosColors.borderOf(context)
      : PosColors.border;
  return InputDecoration(
    labelText: tr(labelText),
    prefixIcon: prefixIcon,
    isDense: isDense,
    filled: true,
    fillColor: fill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PosColors.primary, width: 1.5),
    ),
  );
}

Widget _buildPaymentMethodDropdown({
  required PaymentMethod value,
  required ValueChanged<PaymentMethod?> onChanged,
}) {
  final methods =
      PaymentMethod.values.where((m) => m != PaymentMethod.credit).toList();
  return Builder(
    builder: (context) => DropdownButtonFormField<PaymentMethod>(
      initialValue: value,
      isExpanded: true,
      dropdownColor: PosColors.cardOf(context),
      borderRadius: BorderRadius.circular(14),
      menuMaxHeight: 320,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: PosColors.textSecondary,
      ),
      decoration: _poDropdownDecoration(
        context: context,
        labelText: tr('ပေးချေမှုနည်းလမ်း'),
        isDense: true,
      ),
      selectedItemBuilder: (context) => methods
          .map(
            (m) => Row(
              children: [
                Icon(_paymentMethodIcon(m), size: 18, color: PosColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    m.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
          )
          .toList(),
      items: methods
          .map(
            (m) => DropdownMenuItem(
              value: m,
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: PosColors.surfaceMutedOf(context),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      _paymentMethodIcon(m),
                      size: 16,
                      color: m == value
                          ? PosColors.primary
                          : PosColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      m.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            m == value ? FontWeight.w700 : FontWeight.w500,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  if (m == value)
                    const Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: PosColors.primary,
                    ),
                ],
              ),
            ),
          )
          .toList(),
      onChanged: onChanged,
    ),
  );
}

/// Toggle for deducting a Cash supplier/PO payment from the open Shift's cash drawer.
class _CashDrawerDeductToggle extends ConsumerWidget {
  const _CashDrawerDeductToggle({
    super.key,
    required this.value,
    required this.amount,
    required this.onChanged,
    this.switchKey,
  });

  final bool value;
  final int amount;
  final ValueChanged<bool> onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final shiftState = ref.watch(shiftNotifierProvider);
    final hasOpenShift = shiftState.openShift != null;
    final drawerCash = shiftState.activeReport?.expectedCash;

    if (!hasOpenShift) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: PosColors.surfaceMutedOf(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: PosColors.borderOf(context)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.info_outline,
              size: 15,
              color: PosColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                english
                    ? 'No open Shift: Cash drawer will not be deducted.'
                    : 'လက်ရှိ Shift မဖွင့်ထားသဖြင့် Cash Drawer မှ မနှုတ်ပါ။',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final exceedsDrawer =
        value && drawerCash != null && amount > 0 && amount > drawerCash;

    return Material(
      color: exceedsDrawer
          ? PosColors.warning.withValues(alpha: 0.1)
          : value
          ? PosColors.primarySoftOf(context)
          : PosColors.surfaceMutedOf(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: exceedsDrawer
              ? PosColors.warning.withValues(alpha: 0.45)
              : value
              ? PosColors.primary.withValues(alpha: 0.35)
              : PosColors.borderOf(context),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile.adaptive(
        key: switchKey,
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        value: value,
        onChanged: onChanged,
        title: Text(
          english
              ? 'Deduct from Cash Drawer'
              : 'အံဆွဲထဲမှ နှုတ်မည် (Cash Drawer)',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          exceedsDrawer
              ? (english
                    ? 'Exceeds drawer cash (${formatMmk(drawerCash)}). Turn OFF if paid from outside/safe.'
                    : 'အံဆွဲလက်ကျန် (${formatMmk(drawerCash)}) ထက် ပိုနေပါသည် — အပြင်ငွေ/မီးခံသေတ္တာမှ ပေးပါက ပိတ်ထားပါ။')
              : value
              ? (english
                    ? 'Drawer balance: ${drawerCash != null ? formatMmk(drawerCash) : '-'} · Turn OFF if paid from outside cash.'
                    : 'အံဆွဲလက်ကျန်: ${drawerCash != null ? formatMmk(drawerCash) : '-'} · အပြင်ငွေမှပေးပါက ပိတ်ထားပါ။')
              : (english
                    ? 'Paid from outside/safe — Cash Drawer will NOT be deducted.'
                    : 'အပြင်ငွေ/မီးခံသေတ္တာမှ ပေးချေမှု — Cash Drawer မှ မနှုတ်ပါ။'),
          style: TextStyle(
            fontSize: 11,
            fontWeight: exceedsDrawer ? FontWeight.w600 : FontWeight.w500,
            color: exceedsDrawer
                ? PosColors.warning
                : PosColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PoCostChangeInfo {
  const _PoCostChangeInfo({
    required this.productName,
    required this.unitName,
    required this.originalUnitCost,
    required this.newUnitCost,
    this.retailUnitPrice,
  });

  final String productName;
  final String unitName;
  final int originalUnitCost;
  final int newUnitCost;
  final int? retailUnitPrice;

  int get diff => newUnitCost - originalUnitCost;
  bool get hasChange => diff != 0;
  bool get isIncrease => diff > 0;
  bool get exceedsRetailPrice =>
      retailUnitPrice != null &&
      retailUnitPrice! > 0 &&
      newUnitCost >= retailUnitPrice!;

  double? get percentChange =>
      originalUnitCost > 0 ? (diff / originalUnitCost) * 100 : null;
}

class _PoCostChangeBadge extends StatelessWidget {
  const _PoCostChangeBadge({required this.info, required this.english});

  final _PoCostChangeInfo info;
  final bool english;

  @override
  Widget build(BuildContext context) {
    if (!info.hasChange) return const SizedBox.shrink();
    final isDanger = info.exceedsRetailPrice;
    final color = isDanger
        ? PosColors.danger
        : info.isIncrease
        ? PosColors.warning
        : PosColors.success;
    final sign = info.isIncrease ? '+' : '';
    final pct = info.percentChange;
    final pctText = pct != null ? ' ($sign${pct.toStringAsFixed(0)}%)' : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDanger
                    ? Icons.warning_amber_rounded
                    : info.isIncrease
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                size: 15,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  english
                      ? 'Original cost changed: ${formatMmk(info.originalUnitCost)} → ${formatMmk(info.newUnitCost)} ($sign${formatMmk(info.diff)}$pctText)'
                      : 'မူရင်းအရင်းဈေး ပြောင်းလဲ: ${formatMmk(info.originalUnitCost)} → ${formatMmk(info.newUnitCost)} ($sign${formatMmk(info.diff)}$pctText)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (isDanger) ...[
            const SizedBox(height: 3),
            Text(
              english
                  ? 'Warning: New cost is >= selling price (${formatMmk(info.retailUnitPrice!)}).'
                  : 'သတိပြုရန် - အရင်းဈေးအသစ်သည် လက်ရှိရောင်းဈေး (${formatMmk(info.retailUnitPrice!)}) ထက် များ/တူနေပါသည်။',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: PosColors.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<bool> _showPoCostChangeAlertDialog(
  BuildContext context, {
  required List<_PoCostChangeInfo> changes,
  required bool english,
}) async {
  if (changes.isEmpty) return true;
  final hasMarginWarning = changes.any((c) => c.exceedsRetailPrice);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final accent = hasMarginWarning ? PosColors.danger : PosColors.warning;
      return Dialog(
        key: const Key('po_cost_change_alert_dialog'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: PosColors.surfaceOf(ctx),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
                decoration: BoxDecoration(
                  color: PosColors.cardOf(ctx),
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
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.price_change_outlined,
                        color: accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            english
                                ? 'Cost Price Change Alert'
                                : 'အရင်းဈေး ပြောင်းလဲမှု သတိပေးချက်',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: PosColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            english
                                ? '${changes.length} item(s) differ from original cost price.'
                                : 'ပစ္စည်း ${changes.length} မျိုး၏ အရင်းဈေးသည် မူရင်းဈေးနှင့် ကွာဟနေပါသည်။',
                            style: const TextStyle(
                              fontSize: 12,
                              color: PosColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: PosColors.borderOf(ctx)),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final c in changes) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: PosColors.cardOf(ctx),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: c.exceedsRetailPrice
                                  ? PosColors.danger.withValues(alpha: 0.45)
                                  : PosColors.borderOf(ctx),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${c.productName} (${c.unitName})',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (c.isIncrease
                                                  ? PosColors.warning
                                                  : PosColors.success)
                                              .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${c.isIncrease ? '+' : ''}${formatMmk(c.diff)}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: c.isIncrease
                                            ? PosColors.warning
                                            : PosColors.success,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${english ? 'Original' : 'မူရင်း'}: ${formatMmk(c.originalUnitCost)}  →  ${english ? 'New' : 'အသစ်'}: ${formatMmk(c.newUnitCost)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.textSecondary,
                                ),
                              ),
                              if (c.exceedsRetailPrice) ...[
                                const SizedBox(height: 4),
                                Text(
                                  english
                                      ? 'New cost >= selling price (${formatMmk(c.retailUnitPrice!)})!'
                                      : 'အရင်းဈေးအသစ်သည် ရောင်းဈေး (${formatMmk(c.retailUnitPrice!)}) ထက် များ/တူနေပါသည်!',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.danger,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: PosColors.borderOf(ctx)),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                decoration: BoxDecoration(
                  color: PosColors.cardOf(ctx),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(20),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('po_cost_change_cancel_button'),
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: Text(english ? 'Review' : 'ပြန်စစ်မည်'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('po_cost_change_confirm_button'),
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(english ? 'Continue' : 'ဆက်လက်သိမ်းမည်'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  return confirmed ?? false;
}
