import 'package:flutter/services.dart';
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

part 'cart/cart_line_tile.dart';
part 'cart/cart_dialogs.dart';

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
        color: PosColors.cardOf(context),
        border: Border(
          left: showHeaderClose
              ? BorderSide.none
              : BorderSide(color: PosColors.borderOf(context)),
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
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimaryOf(context),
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
                        onEditQty: () async {
                          final businessConfig = ref.read(
                            shopBusinessConfigProvider,
                          );
                          final entered = await showDialog<double>(
                            context: context,
                            builder: (_) => _QtyInputDialog(
                              productName: line.product.name,
                              unitName: line.unit.unitName,
                              initialQty: line.qty,
                              allowDecimal: businessConfig.features.decimalQty,
                            ),
                          );
                          if (entered == null) return;
                          final err = notifier.updateLineQty(index, entered);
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
                  if (items.isNotEmpty &&
                      ref.watch(shopBusinessConfigProvider).features.quotation) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('cart_quotation_button'),
                        onPressed: () {
                          final shopName =
                              ref.read(authNotifierProvider).session?.shop.name ??
                              'Corner Shop';
                          final english =
                              ref.read(appLanguageProvider) == AppLanguage.en;
                          final buf = StringBuffer();
                          buf.writeln(
                            english
                                ? '=== QUOTATION ($shopName) ==='
                                : '=== ခန့်မှန်းကုန်ကျစရိတ် (Quotation) — $shopName ===',
                          );
                          if (state.customerName.trim().isNotEmpty) {
                            buf.writeln(
                              '${english ? 'Customer' : 'ဖောက်သည်'}: ${state.customerName.trim()}',
                            );
                          }
                          buf.writeln('');
                          for (var i = 0; i < items.length; i++) {
                            final line = items[i];
                            final meta = <String>[
                              if (line.product.brand != null &&
                                  line.product.brand!.isNotEmpty)
                                line.product.brand!,
                              if (line.product.dimensions != null &&
                                  line.product.dimensions!.isNotEmpty)
                                line.product.dimensions!,
                              if (line.product.warrantyMonths > 0)
                                english
                                    ? 'Warranty ${line.product.warrantyMonths}m'
                                    : 'အာမခံ ${line.product.warrantyMonths} လ',
                            ];
                            final metaStr = meta.isEmpty
                                ? ''
                                : ' [${meta.join(', ')}]';
                            buf.writeln(
                              '${i + 1}. ${line.product.name}$metaStr — ${formatQty(line.qty)} ${line.unit.unitName} × ${formatMmk(line.unitPrice)} = ${formatMmk(line.netTotal)}',
                            );
                          }
                          buf.writeln('');
                          if (totals.orderDiscount > 0) {
                            buf.writeln(
                              '${english ? 'Discount' : 'လျှော့ဈေး'}: -${formatMmk(totals.orderDiscount)}',
                            );
                          }
                          if (totals.tax.taxAmount > 0) {
                            buf.writeln(
                              '${english ? 'Tax' : 'အခွန်'}: ${formatMmk(totals.tax.taxAmount)}',
                            );
                          }
                          buf.writeln(
                            '${english ? 'Estimated Total' : 'စုစုပေါင်း ကျသင့်ငွေ'}: ${formatMmk(totals.grandTotal)}',
                          );
                          Clipboard.setData(
                            ClipboardData(text: buf.toString().trim()),
                          );
                          onShowMessage?.call(
                            english
                                ? 'Quotation copied to clipboard'
                                : 'ခန့်မှန်းကုန်ကျစရိတ် (Quotation) ကို Copy ကူးပြီးပါပြီ (Viber/Messenger တွင် Paste လုပ်နိုင်ပါသည်)',
                          );
                        },
                        icon: const Icon(Icons.description_outlined, size: 17),
                        label: Text(
                          ref.watch(appLanguageProvider) == AppLanguage.en
                              ? 'Copy Quotation'
                              : 'ခန့်မှန်းကုန်ကျစရိတ် (Quotation Copy)',
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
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
