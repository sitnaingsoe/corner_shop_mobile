import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/cart_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/di_providers.dart';
import '../providers/shift_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'pin_dialogs.dart';
import 'shift_dialogs.dart';
import 'sync_status_dialog.dart';

class _DiscountSelection {
  const _DiscountSelection({required this.mode, required this.value});

  final DiscountMode mode;
  final int value;
}

class CartPanel extends ConsumerWidget {
  const CartPanel({
    super.key,
    required this.onChargePressed,
    this.onShowMessage,
    this.showHeaderClose = false,
  });

  final VoidCallback onChargePressed;
  final void Function(String message)? onShowMessage;
  final bool showHeaderClose;

  Future<void> _editDiscountWithApproval(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required DiscountMode initialMode,
    required int initialValue,
    required int maxAmount,
    required void Function(_DiscountSelection value, StaffMember approver)
    onSave,
  }) async {
    final approver = await requestManagerApproval(
      context,
      ref,
      actionTitle: title,
    );
    if (approver == null || !context.mounted) return;
    final result = await showDialog<_DiscountSelection>(
      context: context,
      builder: (_) => _DiscountInputDialog(
        title: title,
        initialMode: initialMode,
        initialValue: initialValue,
        maxAmount: maxAmount,
      ),
    );
    if (result != null) {
      onSave(result, approver);
    }
  }

  Future<void> _holdCurrentBillDialog(
    BuildContext context,
    WidgetRef ref,
    CartState state,
  ) async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => _HoldBillLabelDialog(
        initialLabel: state.displayCustomerName,
        defaultIndex: state.heldBills.length + 1,
      ),
    );
    if (label == null) return;
    final held = await ref
        .read(cartNotifierProvider.notifier)
        .holdCurrentBill(label: label);
    if (held != null) {
      onShowMessage?.call('"${held.label}" ကို ခဏဆိုင်းထားပြီးပါပြီ။');
    }
  }

  Future<void> _openHeldBillsDialog(BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _HeldBillsDialog(
        onResumed: (message) {
          onShowMessage?.call(message);
        },
      ),
    );
  }

  Future<void> _editCustomerDialog(
    BuildContext context,
    WidgetRef ref,
    String initialName,
  ) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _CustomerNameDialog(initialName: initialName),
    );
    if (result != null) {
      ref.read(cartNotifierProvider.notifier).setCustomerName(result);
    }
  }

  Future<void> _confirmClearCart(
    BuildContext context,
    CartNotifier notifier,
    int itemCount,
    bool isEnglish,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ဈေးခြင်းတောင်း ရှင်းမလား?'),
        content: Text(
          isEnglish
              ? 'Remove all $itemCount items from the current sale?'
              : 'လက်ရှိအရောင်းထဲရှိ ပစ္စည်း $itemCount ခုလုံးကို ဖယ်ရှားမည်လား?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          FilledButton(
            key: const Key('confirm_clear_cart_button'),
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ရှင်းမည်'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      notifier.clearCart();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cartNotifierProvider);
    final notifier = ref.read(cartNotifierProvider.notifier);
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;
    final useLive = ref.watch(
      authNotifierProvider.select((s) => s.useLiveServer),
    );
    final showSync = useLive && ref.watch(serverPosSyncEnabledProvider);
    final hasOpenShift = ref.watch(
      shiftNotifierProvider.select((s) => s.hasOpenShift),
    );
    final items = state.cart;
    final totals = ref.watch(cartTotalsProvider);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          left: showHeaderClose
              ? BorderSide.none
              : const BorderSide(color: PosColors.border),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.shopping_cart_outlined,
                      color: PosColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isEnglish
                            ? 'Current Sale (${totals.totalUnitCount})'
                            : 'လက်ရှိအရောင်း (${totals.totalUnitCount})',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                    if (showSync) ...[
                      const SizedBox(width: 6),
                      const SyncStatusPill(compact: false),
                    ],
                    if (showHeaderClose)
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                if (state.heldBills.isNotEmpty || items.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (state.heldBills.isNotEmpty)
                        FilledButton.tonalIcon(
                          key: const Key('held_bills_button'),
                          onPressed: () => _openHeldBillsDialog(context, ref),
                          icon: const Icon(
                            Icons.pause_presentation_outlined,
                            size: 16,
                          ),
                          label: Text(
                            isEnglish
                                ? 'Held (${state.heldBills.length})'
                                : 'ဆိုင်း (${state.heldBills.length})',
                          ),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                        ),
                      if (items.isNotEmpty)
                        OutlinedButton.icon(
                          key: const Key('hold_bill_button'),
                          onPressed: () =>
                              _holdCurrentBillDialog(context, ref, state),
                          icon: const Icon(
                            Icons.pause_circle_outline,
                            size: 16,
                          ),
                          label: const Text('ခဏဆိုင်း'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosColors.warning,
                            side: BorderSide(
                              color: PosColors.warning.withValues(alpha: 0.6),
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                        ),
                      if (items.isNotEmpty)
                        TextButton.icon(
                          key: const Key('clear_cart_button'),
                          onPressed: () => _confirmClearCart(
                            context,
                            notifier,
                            totals.totalUnitCount,
                            isEnglish,
                          ),
                          icon: const Icon(Icons.clear_all, size: 16),
                          label: const Text('ရှင်းမည်'),
                          style: TextButton.styleFrom(
                            foregroundColor: PosColors.danger,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: SegmentedButton<PriceTier>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: PriceTier.retail,
                        label: Text('လက်လီ', overflow: TextOverflow.ellipsis),
                      ),
                      ButtonSegment(
                        value: PriceTier.wholesale,
                        label: Text('လက်ကား', overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    selected: {state.priceTier},
                    onSelectionChanged: (selected) {
                      notifier.setPriceTier(selected.first);
                    },
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: WidgetStateProperty.all(
                        const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: OutlinedButton.icon(
                    onPressed: () => _editCustomerDialog(
                      context,
                      ref,
                      state.displayCustomerName,
                    ),
                    icon: const Icon(Icons.person_outline, size: 16),
                    label: Text(
                      state.displayCustomerName.isEmpty
                          ? 'ဝယ်သူ'
                          : state.displayCustomerName,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: PosColors.border),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_shopping_cart_outlined,
                            size: 46,
                            color: Color(0xFF94A3B8),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'ဈေးခြင်းတောင်း လွတ်နေသည်',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: PosColors.textSecondary,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'အရောင်းစတင်ရန် ပစ္စည်းများကို နှိပ်ပါ သို့မဟုတ် ဘားကုဒ်ဖတ်ပါ။',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final line = items[index];
                      return _CartLineTile(
                        line: line,
                        onDecrement: () {
                          final err = notifier.updateLineQty(
                            index,
                            line.qty - 1,
                          );
                          if (err != null) onShowMessage?.call(err);
                        },
                        onIncrement: () {
                          final err = notifier.updateLineQty(
                            index,
                            line.qty + 1,
                          );
                          if (err != null) onShowMessage?.call(err);
                        },
                        onSelectUnit: (unit) {
                          final err = notifier.changeLineUnit(index, unit);
                          if (err != null) onShowMessage?.call(err);
                        },
                        onEditDiscount: () => _editDiscountWithApproval(
                          context,
                          ref,
                          title: '${line.product.name} လျှော့ဈေး',
                          initialMode: line.discountMode,
                          initialValue: line.discountValue,
                          maxAmount: line.grossTotal,
                          onSave: (val, approver) =>
                              notifier.updateLineDiscount(
                                index,
                                val.value,
                                mode: val.mode,
                                approvedBy: approver,
                              ),
                        ),
                        onRemove: () => notifier.removeLine(index),
                      );
                    },
                  ),
          ),
          const Divider(height: 1, color: PosColors.border),
          if (!hasOpenShift)
            Container(
              key: const Key('cart_shift_closed_banner'),
              color: PosColors.warning.withValues(alpha: 0.14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 18,
                    color: PosColors.warning,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Shift မဖွင့်ရသေးပါ — အရောင်းမလုပ်မီ Shift ဖွင့်ပါ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('cart_open_shift_button'),
                    onPressed: () => showOpenShiftDialog(context),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Shift ဖွင့်မည်'),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.all(16),
            color: PosColors.surface,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SummaryRow(
                    label: 'စုစုပေါင်း',
                    value: formatMmk(totals.subtotal),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          key: const Key('order_discount_button'),
                          onTap: items.isEmpty
                              ? null
                              : () => _editDiscountWithApproval(
                                  context,
                                  ref,
                                  title: 'ဘောင်ချာတစ်ခုလုံး လျှော့ဈေး',
                                  initialMode: state.orderDiscountMode,
                                  initialValue: state.orderDiscountValue,
                                  maxAmount: totals.subtotal,
                                  onSave: (val, approver) =>
                                      notifier.setOrderDiscount(
                                        val.value,
                                        mode: val.mode,
                                        approvedBy: approver,
                                      ),
                                ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'စုစုပေါင်း လျှော့ဈေး',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: PosColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(
                                Icons.edit_outlined,
                                size: 14,
                                color: PosColors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        totals.orderDiscount > 0
                            ? (state.orderDiscountMode ==
                                          DiscountMode.percent &&
                                      state.orderDiscountValue > 0
                                  ? '-${state.orderDiscountValue}% (-${formatMmk(totals.orderDiscount)})'
                                  : '-${formatMmk(totals.orderDiscount)}')
                            : '0 ကျပ်',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: totals.orderDiscount > 0
                              ? PosColors.danger
                              : PosColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (totals.tax.taxAmount > 0) ...[
                    const SizedBox(height: 6),
                    _SummaryRow(
                      label:
                          'အခွန် (${totals.tax.ratePercent.toStringAsFixed(0)}%)',
                      value: formatMmk(totals.tax.taxAmount),
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Divider(height: 1, color: PosColors.border),
                  ),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'ကျသင့်ငွေ',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: PosColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        key: const Key('cart_grand_total'),
                        formatMmk(totals.grandTotal),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: PosColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('charge_button'),
                      onPressed: items.isEmpty ? null : onChargePressed,
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(
                        items.isEmpty
                            ? 'ပစ္စည်းထည့်ပြီး ငွေရှင်းပါ'
                            : 'ငွေရှင်းမည် • ${formatMmk(totals.grandTotal)}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CartLineTile extends StatelessWidget {
  const _CartLineTile({
    required this.line,
    required this.onDecrement,
    required this.onIncrement,
    required this.onSelectUnit,
    required this.onEditDiscount,
    required this.onRemove,
  });

  final CartLine line;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final void Function(ProductUnit unit) onSelectUnit;
  final VoidCallback onEditDiscount;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final hasMultipleUnits = line.product.units.length > 1;

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.product.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatMmk(line.unitPrice)} / ${line.unit.unitName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline, size: 18),
                color: PosColors.textSecondary,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasMultipleUnits)
                      PopupMenuButton<ProductUnit>(
                        initialValue: line.unit,
                        onSelected: onSelectUnit,
                        itemBuilder: (_) => line.product.units
                            .map(
                              (u) => PopupMenuItem(
                                value: u,
                                child: Text(u.unitName),
                              ),
                            )
                            .toList(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.primaryLight,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                line.unit.unitName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.primary,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.arrow_drop_down,
                                size: 16,
                                color: PosColors.primary,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Text(
                          line.unit.unitName,
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: onEditDiscount,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          line.discountAmount > 0
                              ? (line.discountMode == DiscountMode.percent &&
                                        line.discountValue > 0
                                    ? '-${line.discountValue}% (-${formatMmk(line.discountAmount)})'
                                    : '-${formatMmk(line.discountAmount)}')
                              : '+ လျှော့ဈေး',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: line.discountAmount > 0
                                ? PosColors.danger
                                : PosColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: Key('cart_line_dec_${line.product.sku}'),
                            onPressed: onDecrement,
                            icon: const Icon(Icons.remove, size: 16),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              formatQty(line.qty),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            key: Key('cart_line_inc_${line.product.sku}'),
                            onPressed: onIncrement,
                            icon: const Icon(Icons.add, size: 16),
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      formatMmk(line.netTotal),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: PosColors.textSecondary),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: PosColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _DiscountInputDialog extends StatefulWidget {
  const _DiscountInputDialog({
    required this.title,
    required this.initialMode,
    required this.initialValue,
    required this.maxAmount,
  });

  final String title;
  final DiscountMode initialMode;
  final int initialValue;
  final int maxAmount;

  @override
  State<_DiscountInputDialog> createState() => _DiscountInputDialogState();
}

class _DiscountInputDialogState extends State<_DiscountInputDialog> {
  late DiscountMode _mode;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _controller = TextEditingController(
      text: widget.initialValue > 0 ? widget.initialValue.toString() : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _parsedRaw => int.tryParse(_controller.text.trim()) ?? 0;

  int get _clampedValue => _mode == DiscountMode.percent
      ? _parsedRaw.clamp(0, 100)
      : _parsedRaw.clamp(0, widget.maxAmount);

  int get _computedAmount => DiscountMath.computeDiscountAmount(
    baseAmount: widget.maxAmount,
    mode: _mode,
    value: _clampedValue,
  );

  void _switchMode(DiscountMode next) {
    if (_mode == next) return;
    setState(() {
      _mode = next;
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final previewNet = (widget.maxAmount - _computedAmount).clamp(
      0,
      widget.maxAmount,
    );

    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<DiscountMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: DiscountMode.amount,
                  label: Text(
                    'ကျပ် (Amount)',
                    key: Key('discount_mode_amount'),
                  ),
                ),
                ButtonSegment(
                  value: DiscountMode.percent,
                  label: Text(
                    'ရာခိုင်နှုန်း (%)',
                    key: Key('discount_mode_percent'),
                  ),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (sel) => _switchMode(sel.first),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('discount_value_field'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: _mode == DiscountMode.percent
                    ? 'လျှော့ဈေး ရာခိုင်နှုန်း (%)'
                    : 'လျှော့ဈေး ပမာဏ (ကျပ်)',
                helperText: _mode == DiscountMode.percent
                    ? '0% မှ 100% အတွင်း (မူရင်း: ${formatMmk(widget.maxAmount)})'
                    : 'အများဆုံး: ${formatMmk(widget.maxAmount)}',
              ),
            ),
            if (_mode == DiscountMode.percent) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final pct in [5, 10, 15, 20])
                    ActionChip(
                      key: Key('discount_pct_chip_$pct'),
                      label: Text('$pct%'),
                      onPressed: () {
                        _controller.text = pct.toString();
                        setState(() {});
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: PosColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PosColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'လျှော့ငွေ:',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      Text(
                        _computedAmount > 0
                            ? '-${formatMmk(_computedAmount)}'
                            : '0 ကျပ်',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PosColors.danger,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'ကျန်ငွေ:',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      Text(
                        formatMmk(previewNet),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: PosColors.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        if (widget.initialValue > 0)
          TextButton(
            onPressed: () => Navigator.of(context).pop(
              const _DiscountSelection(mode: DiscountMode.amount, value: 0),
            ),
            child: const Text('ဖျက်မည်'),
          ),
        FilledButton(
          key: const Key('confirm_discount_button'),
          onPressed: () =>
              Navigator.of(context)
                  .pop(_DiscountSelection(mode: _mode, value: _clampedValue)),
          child: const Text('အတည်ပြုမည်'),
        ),
      ],
    );
  }
}

class _HoldBillLabelDialog extends StatefulWidget {
  const _HoldBillLabelDialog({
    required this.initialLabel,
    required this.defaultIndex,
  });

  final String initialLabel;
  final int defaultIndex;

  @override
  State<_HoldBillLabelDialog> createState() => _HoldBillLabelDialogState();
}

class _HoldBillLabelDialogState extends State<_HoldBillLabelDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialLabel.trim().isNotEmpty
          ? widget.initialLabel.trim()
          : 'ဆိုင်းဘောင်ချာ #${widget.defaultIndex}',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ဘောင်ချာ ခဏဆိုင်းထားရန်'),
      content: TextField(
        key: const Key('hold_bill_label_field'),
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('မှတ်ချက် / ဝယ်သူအမည်'),
          hintText: tr('ဥပမာ - ကိုမင်း / ပစ္စည်းသွားထပ်ယူ'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton.icon(
          key: const Key('confirm_hold_bill_button'),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          icon: const Icon(Icons.pause_circle_outline, size: 18),
          label: const Text('ဆိုင်းထားမည်'),
        ),
      ],
    );
  }
}

class _HeldBillsDialog extends ConsumerWidget {
  const _HeldBillsDialog({required this.onResumed});

  final void Function(String message) onResumed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cartNotifierProvider);
    final notifier = ref.read(cartNotifierProvider.notifier);
    final heldBills = state.heldBills;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 540),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.pause_presentation_outlined,
                    color: PosColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ခဏဆိုင်းထားသော ဘောင်ချာများ (${heldBills.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (state.cart.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosColors.warning.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'ဘောင်ချာဟောင်းကို ပြန်ဖွင့်ပါက လက်ရှိဈေးခြင်းတောင်းကို အလိုအလျောက် ခဏဆိုင်းထားပေးပါမည်။',
                    style: TextStyle(
                      fontSize: 12,
                      color: PosColors.textPrimary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (heldBills.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    'ခဏဆိုင်းထားသော ဘောင်ချာ မရှိပါ။',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: PosColors.textSecondary),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: heldBills.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final bill = heldBills[index];
                      return Container(
                        padding: const EdgeInsets.all(12),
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
                                    bill.label,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  formatMmk(bill.estimatedNetBeforeTax),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: PosColors.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${bill.items.length} မျိုး (${bill.totalUnitCount} ခု) • ${formatDateTime(bill.heldAt)} • ${bill.heldByName}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: PosColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  key: Key('delete_held_bill_${bill.id}'),
                                  onPressed: () =>
                                      notifier.removeHeldBill(bill.id),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 16,
                                  ),
                                  label: const Text('ဖျက်မည်'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: PosColors.danger,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.icon(
                                  key: Key('resume_held_bill_${bill.id}'),
                                  onPressed: () async {
                                    final warning = await notifier
                                        .resumeHeldBill(bill.id);
                                    if (!context.mounted) return;
                                    Navigator.of(context).pop();
                                    onResumed(
                                      warning ??
                                          '"${bill.label}" ကို ပြန်ဖွင့်ပြီးပါပြီ။',
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.play_arrow_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('ပြန်ဖွင့်မည်'),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerNameDialog extends StatefulWidget {
  const _CustomerNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_CustomerNameDialog> createState() => _CustomerNameDialogState();
}

class _CustomerNameDialogState extends State<_CustomerNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ဝယ်သူအမည် / မှတ်ချက်'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('ဝယ်သူအမည် (သို့မဟုတ် စားပွဲနံပါတ်)'),
          hintText: tr('ဥပမာ - ကိုမင်း / စားပွဲ ၂'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('သိမ်းမည်'),
        ),
      ],
    );
  }
}
