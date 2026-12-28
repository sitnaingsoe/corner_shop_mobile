part of '../purchase_management_view.dart';

class RecordSupplierPaymentDialog extends ConsumerStatefulWidget {
  const RecordSupplierPaymentDialog({
    super.key,
    required this.supplier,
    this.initialOrder,
  });

  final Supplier supplier;
  final PurchaseOrder? initialOrder;

  @override
  ConsumerState<RecordSupplierPaymentDialog> createState() =>
      _RecordSupplierPaymentDialogState();
}

class _RecordSupplierPaymentDialogState
    extends ConsumerState<RecordSupplierPaymentDialog> {
  late final TextEditingController _amountController;
  String? _selectedOrderId;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  final _refController = TextEditingController();
  final _noteController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedOrderId = widget.initialOrder?.id;
    final defaultAmount =
        widget.initialOrder?.balanceDue ?? widget.supplier.payableBalance;
    _amountController = TextEditingController(text: defaultAmount.toString());
  }

  @override
  void dispose() {
    _amountController.dispose();
    _refController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  PurchaseOrder? _resolveSelectedOrder(List<PurchaseOrder> unpaidOrders) {
    if (_selectedOrderId == null) return null;
    for (final po in unpaidOrders) {
      if (po.id == _selectedOrderId) return po;
    }
    if (widget.initialOrder?.id == _selectedOrderId) {
      return widget.initialOrder;
    }
    return null;
  }

  Future<void> _submit(int maxAllowedDue) async {
    final amount = int.tryParse(_amountController.text.trim()) ?? 0;
    if (amount <= 0) {
      setState(() => _error = 'ပေးချေငွေပမာဏ ထည့်သွင်းပါ။');
      return;
    }
    if (maxAllowedDue > 0 && amount > maxAllowedDue) {
      setState(
        () => _error =
            'ပေးချေငွေသည် ပေးရန်ကျန်ငွေ (${formatMmk(maxAllowedDue)}) ထက် ကျော်လွန်နေပါသည်။',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });

    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .recordSupplierPayment(
          supplierId: widget.supplier.id,
          amount: amount,
          paymentMethod: _paymentMethod,
          purchaseOrderId: _selectedOrderId,
          referenceNo: _refController.text.trim(),
          note: _noteController.text.trim(),
        );
    if (!mounted) return;
    if (res.error != null || res.entry == null) {
      setState(() {
        _submitting = false;
        _error = res.error ?? 'ငွေပေးချေမှု မအောင်မြင်ပါ။';
      });
      return;
    }
    Navigator.of(context).pop(res.entry);
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final purchaseState = ref.watch(purchaseNotifierProvider);
    final hasOpenShift = ref.watch(
      shiftNotifierProvider.select((s) => s.openShift != null),
    );
    final unpaidOrders = purchaseState.unpaidOrdersForSupplier(
      widget.supplier.id,
    );
    final selectedOrder = _resolveSelectedOrder(unpaidOrders);

    final currentDue = widget.supplier.payableBalance;
    final poDue = selectedOrder?.balanceDue;
    final maxAllowedDue = poDue ?? currentDue;
    final payNow = int.tryParse(_amountController.text.trim()) ?? 0;
    final isOverpaying = maxAllowedDue > 0 && payNow > maxAllowedDue;
    final remainingAfter = (currentDue - payNow).clamp(0, currentDue);
    final quickFull = poDue ?? currentDue;
    final quickHalf = (quickFull / 2).round();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 490, maxHeight: 740),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.payments_outlined,
              title: 'Supplier ပေးရန်ကျန် (AP) ပေးချေမှု',
              subtitle: selectedOrder != null
                  ? '${widget.supplier.name} · ${selectedOrder.poNumber}'
                  : widget.supplier.name,
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Balance overview card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _PoSummaryChip(
                            label: english ? 'Current AP Due' : 'လက်ရှိ ပေးရန်ကျန်',
                            value: formatMmk(currentDue),
                            valueColor: currentDue > 0
                                ? PosColors.danger
                                : PosColors.success,
                            backgroundColor: currentDue > 0
                                ? PosColors.danger.withValues(alpha: 0.08)
                                : PosColors.success.withValues(alpha: 0.08),
                          ),
                          if (poDue != null && selectedOrder != null)
                            _PoSummaryChip(
                              label: english
                                  ? '${selectedOrder.poNumber} Due'
                                  : '${selectedOrder.poNumber} ကျန်',
                              value: formatMmk(poDue),
                              valueColor: PosColors.warning,
                              backgroundColor: PosColors.warning.withValues(
                                alpha: 0.08,
                              ),
                            ),
                          _PoSummaryChip(
                            label: english ? 'After Payment' : 'ပေးပြီးကျန်မည်',
                            value: formatMmk(remainingAfter),
                            valueColor: remainingAfter > 0
                                ? PosColors.textPrimary
                                : PosColors.success,
                            backgroundColor: remainingAfter == 0
                                ? PosColors.success.withValues(alpha: 0.08)
                                : PosColors.surfaceMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Payment form card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (unpaidOrders.isNotEmpty) ...[
                            DropdownButtonFormField<String?>(
                              key: const Key('supplier_payment_po_dropdown'),
                              initialValue: selectedOrder?.id,
                              isExpanded: true,
                              decoration: _poDropdownDecoration(
                                labelText: english
                                    ? 'Allocate to PO'
                                    : 'ဘယ် PO အတွက် ပေးမလဲ?',
                                prefixIcon: const Icon(
                                  Icons.receipt_long_outlined,
                                  size: 20,
                                ),
                              ),
                              items: [
                                DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(
                                    english
                                        ? 'Auto (Oldest PO first — FIFO)'
                                        : 'Auto (အဟောင်းဆုံး PO မှစ၍ ဖြတ်မည်)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                for (final po in unpaidOrders)
                                  DropdownMenuItem<String?>(
                                    value: po.id,
                                    child: Text(
                                      '${po.poNumber} · ကျန် ${formatMmk(po.balanceDue)}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (nextId) {
                                setState(() {
                                  _selectedOrderId = nextId;
                                  _error = null;
                                  final nextOrder = nextId == null
                                      ? null
                                      : unpaidOrders
                                            .where((o) => o.id == nextId)
                                            .firstOrNull;
                                  final targetAmount =
                                      nextOrder?.balanceDue ?? currentDue;
                                  _amountController.text = targetAmount
                                      .toString();
                                });
                              },
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            key: const Key('supplier_payment_amount_field'),
                            controller: _amountController,
                            onChanged: (_) => setState(() => _error = null),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: tr('ပေးချေငွေ (ကျပ်)'),
                              prefixIcon: const Icon(
                                Icons.payments_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          if (isOverpaying) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: PosColors.warning.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: PosColors.warning.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.warning_amber_rounded,
                                    size: 16,
                                    color: PosColors.warning,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      english
                                          ? 'Amount exceeds remaining due (${formatMmk(maxAllowedDue)}).'
                                          : 'ပေးချေငွေသည် ကျန်ငွေ (${formatMmk(maxAllowedDue)}) ထက် ကျော်လွန်နေပါသည်။',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: PosColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (quickFull > 0) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.check_circle_outline,
                                    size: 16,
                                    color: PosColors.success,
                                  ),
                                  label: Text(
                                    english
                                        ? 'Pay full (${formatMmk(quickFull)})'
                                        : 'အပြည့်ပေး (${formatMmk(quickFull)})',
                                  ),
                                  onPressed: () {
                                    _amountController.text = quickFull
                                        .toString();
                                    setState(() => _error = null);
                                  },
                                ),
                                if (quickHalf > 0 && quickHalf < quickFull)
                                  ActionChip(
                                    label: Text(
                                      english
                                          ? 'Half (${formatMmk(quickHalf)})'
                                          : 'တစ်ဝက် (${formatMmk(quickHalf)})',
                                    ),
                                    onPressed: () {
                                      _amountController.text = quickHalf
                                          .toString();
                                      setState(() => _error = null);
                                    },
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          _buildPaymentMethodDropdown(
                            value: _paymentMethod,
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _paymentMethod = v);
                              }
                            },
                          ),
                          if (_paymentMethod == PaymentMethod.cash) ...[
                            const SizedBox(height: 8),
                            Container(
                              key: const Key('supplier_payment_cash_drawer_info'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: (hasOpenShift
                                        ? PosColors.primary
                                        : PosColors.textSecondary)
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    hasOpenShift
                                        ? Icons.point_of_sale_outlined
                                        : Icons.info_outline,
                                    size: 15,
                                    color: hasOpenShift
                                        ? PosColors.primaryDark
                                        : PosColors.textSecondary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      hasOpenShift
                                          ? (english
                                                ? 'Cash payment will be recorded as Cash Out in the open Shift drawer.'
                                                : 'ငွေသားပေးချေမှုသည် လက်ရှိ Shift Cash Drawer မှ Cash Out အဖြစ် Auto နှုတ်သွားပါမည်။')
                                          : (english
                                                ? 'No open Shift: Cash drawer will not be deducted.'
                                                : 'လက်ရှိ Shift မဖွင့်ထားသဖြင့် Cash Drawer မှ မနှုတ်ပါ။'),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: hasOpenShift
                                            ? PosColors.primaryDark
                                            : PosColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            controller: _refController,
                            decoration: InputDecoration(
                              labelText: tr('ပြေစာအမှတ်'),
                              prefixIcon: const Icon(
                                Icons.receipt_long_outlined,
                                size: 20,
                              ),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _noteController,
                            decoration: InputDecoration(
                              labelText: tr('မှတ်ချက်'),
                              prefixIcon: const Icon(
                                Icons.notes_outlined,
                                size: 20,
                              ),
                              isDense: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      _PoErrorBanner(message: _error!),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('confirm_supplier_payment_button'),
                    onPressed: (_submitting || isOverpaying)
                        ? null
                        : () => _submit(maxAllowedDue),
                    icon: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline, size: 18),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
                    label: Text(_submitting ? 'သိမ်းနေသည်...' : 'ပေးချေမည်'),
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
