part of '../purchase_management_view.dart';

class ReceivePurchaseOrderDialog extends ConsumerStatefulWidget {
  const ReceivePurchaseOrderDialog({super.key, required this.order});

  final PurchaseOrder order;

  @override
  ConsumerState<ReceivePurchaseOrderDialog> createState() =>
      _ReceivePurchaseOrderDialogState();
}

class _ReceivePurchaseOrderDialogState
    extends ConsumerState<ReceivePurchaseOrderDialog> {
  static const _wac = CalculateWeightedAverageCostUseCase();

  late final Map<String, TextEditingController> _qtyControllers;
  late final Map<String, TextEditingController> _costControllers;
  final Map<String, DateTime?> _expiryDates = {};
  final _paidNowController = TextEditingController(text: '0');
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  bool _deductFromCashDrawer = true;
  final _refController = TextEditingController();
  final _noteController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qtyControllers = {
      for (final item in widget.order.items)
        item.id: TextEditingController(text: formatQty(item.remainingQty)),
    };
    _costControllers = {
      for (final item in widget.order.items)
        item.id: TextEditingController(text: item.unitCost.toString()),
    };
  }

  @override
  void dispose() {
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    for (final c in _costControllers.values) {
      c.dispose();
    }
    _paidNowController.dispose();
    _refController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int get _batchValue {
    var total = 0;
    for (final item in widget.order.items) {
      final qty = double.tryParse(_qtyControllers[item.id]!.text.trim()) ?? 0;
      final cost = int.tryParse(_costControllers[item.id]!.text.trim()) ?? 0;
      if (qty > 0 && cost >= 0) {
        total += (qty * cost).round();
      }
    }
    return total;
  }

  Future<void> _submit() async {
    final inputs = <ReceivePurchaseItemInput>[];
    for (final item in widget.order.items) {
      if (item.isFullyReceived) continue;
      final qty = double.tryParse(_qtyControllers[item.id]!.text.trim()) ?? 0;
      final cost = int.tryParse(_costControllers[item.id]!.text.trim()) ?? 0;
      if (qty <= 0) continue;
      if (qty > item.remainingQty + 0.0001) {
        setState(
          () => _error =
              '${item.productName} လက်ခံအရေအတွက်သည် ကျန် (${formatQty(item.remainingQty)}) ထက် မကျော်ရပါ။',
        );
        return;
      }
      inputs.add(
        ReceivePurchaseItemInput(
          purchaseOrderItemId: item.id,
          receiveQty: qty,
          unitCostOverride: cost,
          expiryDate: _expiryDates[item.id],
        ),
      );
    }
    if (inputs.isEmpty) {
      setState(() => _error = 'လက်ခံမည့် ပစ္စည်းအရေအတွက် ထည့်သွင်းပါ။');
      return;
    }

    final products = ref.read(catalogNotifierProvider).products;
    final productById = {for (final p in products) p.id: p};
    final costChanges = <_PoCostChangeInfo>[];
    for (final input in inputs) {
      final item = widget.order.items.firstWhere(
        (i) => i.id == input.purchaseOrderItemId,
      );
      final prod = productById[item.productId];
      final originalUnitCost = prod != null
          ? (prod.costPrice * item.conversionToBase).round()
          : item.unitCost;
      final newUnitCost = input.unitCostOverride ?? item.unitCost;
      int? retailUnitPrice;
      if (prod != null) {
        final matchedUnit = prod.units.where((u) => u.id == item.unitId);
        retailUnitPrice = matchedUnit.isNotEmpty
            ? matchedUnit.first.retailPrice
            : (prod.defaultUnit.retailPrice * item.conversionToBase).round();
      }
      if (newUnitCost != originalUnitCost || newUnitCost != item.unitCost) {
        costChanges.add(
          _PoCostChangeInfo(
            productName: item.productName,
            unitName: item.unitName,
            originalUnitCost: originalUnitCost,
            newUnitCost: newUnitCost,
            retailUnitPrice: retailUnitPrice,
          ),
        );
      }
    }
    if (costChanges.isNotEmpty) {
      final english = ref.read(appLanguageProvider) == AppLanguage.en;
      final confirmed = await _showPoCostChangeAlertDialog(
        context,
        changes: costChanges,
        english: english,
      );
      if (!confirmed || !mounted) return;
    }

    final paidNow = int.tryParse(_paidNowController.text.trim()) ?? 0;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .receivePurchaseOrder(
          purchaseOrderId: widget.order.id,
          items: inputs,
          paidNow: paidNow,
          paymentMethod: _paymentMethod,
          referenceNo: _refController.text.trim(),
          note: _noteController.text.trim(),
          deductFromCashDrawer: _deductFromCashDrawer,
        );
    if (!mounted) return;
    if (res.error != null || res.order == null) {
      setState(() {
        _submitting = false;
        _error = res.error ?? 'ကုန်အဝင်လက်ခံမှု မအောင်မြင်ပါ။';
      });
      return;
    }
    Navigator.of(context)
        .pop((order: res.order!, costUpdates: res.costUpdates));
  }

  Future<void> _pickItemExpiryDate(String itemId) async {
    final now = DateTime.now();
    final initial =
        _expiryDates[itemId] ?? now.add(const Duration(days: 90));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 15),
    );
    if (picked != null && mounted) {
      setState(() => _expiryDates[itemId] = picked);
    }
  }

  String _formatExpiry(DateTime d) {
    final local = d.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final products = ref.watch(catalogNotifierProvider).products;
    final byId = {for (final p in products) p.id: p};
    final remainingItems =
        widget.order.items.where((i) => !i.isFullyReceived).toList();
    final batchTotal = _batchValue;
    final paidNow = int.tryParse(_paidNowController.text.trim()) ?? 0;
    final apIncrease = (batchTotal - paidNow).clamp(0, batchTotal);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surfaceOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.move_to_inbox_rounded,
              title: english
                  ? 'Receive ${widget.order.poNumber}'
                  : '${widget.order.poNumber} ကုန်အဝင်လက်ခံရန်',
              subtitle: widget.order.supplierName,
              onClose: () => Navigator.of(context).pop(),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final narrow = constraints.maxWidth < 480;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Step 1: Items to receive
                        _PoStepSection(
                          step: '1',
                          title: english
                              ? 'Items (${remainingItems.length})'
                              : 'ပစ္စည်းများ (${remainingItems.length})',
                          child: Column(
                            children: remainingItems.map((item) {
                              final product = byId[item.productId];
                              final qty =
                                  double.tryParse(
                                    _qtyControllers[item.id]!.text.trim(),
                                  ) ??
                                  0;
                              final unitCost =
                                  int.tryParse(
                                    _costControllers[item.id]!.text.trim(),
                                  ) ??
                                  0;
                              final isBulk = item.conversionToBase > 1;
                              final recvBase = qty * item.conversionToBase;
                              final incomingTotal = (qty * unitCost).round();
                              final newCost = product == null
                                  ? unitCost
                                  : _wac.execute(
                                      currentStockBase: product.stockOnHand,
                                      currentCostPrice: product.costPrice,
                                      receivedBaseQty: recvBase,
                                      totalIncomingCostMmk: incomingTotal,
                                    );

                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: PosColors.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: PosColors.borderOf(context),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.productName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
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
                                            color: PosColors.warning
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            english
                                                ? 'Remaining: ${formatQty(item.remainingQty)} ${item.unitName}'
                                                : 'ကျန်: ${formatQty(item.remainingQty)} ${item.unitName}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.warning,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    if (narrow) ...[
                                      TextField(
                                        key: Key('receive_qty_${item.sku}'),
                                        controller: _qtyControllers[item.id],
                                        onChanged: (_) => setState(() {}),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: InputDecoration(
                                          labelText: english
                                              ? 'Receive qty (${item.unitName})'
                                              : 'လက်ခံအရေအတွက် (${item.unitName})',
                                          isDense: true,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      TextField(
                                        key: Key('receive_cost_${item.sku}'),
                                        controller: _costControllers[item.id],
                                        onChanged: (_) => setState(() {}),
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: english
                                              ? 'Unit cost / ${item.unitName}'
                                              : 'အရင်းဈေး / ${item.unitName}',
                                          isDense: true,
                                        ),
                                      ),
                                    ] else
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              key: Key(
                                                'receive_qty_${item.sku}',
                                              ),
                                              controller:
                                                  _qtyControllers[item.id],
                                              onChanged: (_) => setState(() {}),
                                              keyboardType:
                                                  const TextInputType.numberWithOptions(
                                                    decimal: true,
                                                  ),
                                              decoration: InputDecoration(
                                                labelText: english
                                                    ? 'Receive qty (${item.unitName})'
                                                    : 'လက်ခံအရေအတွက် (${item.unitName})',
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              key: Key(
                                                'receive_cost_${item.sku}',
                                              ),
                                              controller:
                                                  _costControllers[item.id],
                                              onChanged: (_) => setState(() {}),
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: InputDecoration(
                                                labelText: english
                                                    ? 'Unit cost / ${item.unitName}'
                                                    : 'အရင်းဈေး / ${item.unitName}',
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (isBulk) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        english
                                            ? 'Stock in: +${formatQty(recvBase)} ${product?.baseUnitName ?? ''}'
                                            : 'Stock အဝင်: +${formatQty(recvBase)} ${product?.baseUnitName ?? ''}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.primaryDark,
                                        ),
                                      ),
                                    ],
                                    Builder(
                                      builder: (_) {
                                        final origCost = product != null
                                            ? (product.costPrice *
                                                      item.conversionToBase)
                                                  .round()
                                            : item.unitCost;
                                        int? retailUnitPrice;
                                        if (product != null) {
                                          final matchedUnit = product.units
                                              .where(
                                                (u) => u.id == item.unitId,
                                              );
                                          retailUnitPrice =
                                              matchedUnit.isNotEmpty
                                              ? matchedUnit.first.retailPrice
                                              : (product
                                                            .defaultUnit
                                                            .retailPrice *
                                                        item.conversionToBase)
                                                    .round();
                                        }
                                        final info = _PoCostChangeInfo(
                                          productName: item.productName,
                                          unitName: item.unitName,
                                          originalUnitCost: origCost,
                                          newUnitCost: unitCost,
                                          retailUnitPrice: retailUnitPrice,
                                        );
                                        if (!info.hasChange) {
                                          return const SizedBox.shrink();
                                        }
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: _PoCostChangeBadge(
                                            info: info,
                                            english: english,
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.event_available_outlined,
                                          size: 16,
                                          color: _expiryDates[item.id] != null
                                              ? PosColors.primaryDark
                                              : PosColors.textSecondary,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            _expiryDates[item.id] != null
                                                ? (english
                                                      ? 'EXP: ${_formatExpiry(_expiryDates[item.id]!)}'
                                                      : 'သက်တမ်းကုန်ရက်: ${_formatExpiry(_expiryDates[item.id]!)}')
                                                : (english
                                                      ? 'Expiry date (optional)'
                                                      : 'သက်တမ်းကုန်ရက် (ထည့်လိုပါက)'),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight:
                                                  _expiryDates[item.id] != null
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                              color:
                                                  _expiryDates[item.id] != null
                                                      ? PosColors.primaryDark
                                                      : PosColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                        if (_expiryDates[item.id] != null)
                                          IconButton(
                                            key: Key(
                                              'clear_receive_expiry_${item.sku}',
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () => setState(
                                              () => _expiryDates.remove(item.id),
                                            ),
                                            icon: const Icon(
                                              Icons.close,
                                              size: 16,
                                            ),
                                          ),
                                        TextButton.icon(
                                          key: Key(
                                            'pick_receive_expiry_${item.sku}',
                                          ),
                                          style: TextButton.styleFrom(
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                          ),
                                          onPressed: () =>
                                              _pickItemExpiryDate(item.id),
                                          icon: const Icon(
                                            Icons.calendar_today_outlined,
                                            size: 14,
                                          ),
                                          label: Text(
                                            _expiryDates[item.id] == null
                                                ? (english ? 'Set EXP' : 'ရွေးမည်')
                                                : (english
                                                      ? 'Change'
                                                      : 'ပြောင်းမည်'),
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Divider(
                                      height: 1,
                                      color: PosColors.borderOf(context),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        if (product != null &&
                                            newCost != product.costPrice)
                                          Text(
                                            'Avg: ${formatMmk(product.costPrice)} → ${formatMmk(newCost)}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: PosColors.primary,
                                            ),
                                          ),
                                        Text(
                                          formatMmk(incomingTotal),
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: PosColors.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Step 2: Payment & note
                        _PoStepSection(
                          step: '2',
                          title: english ? 'Payment' : 'ငွေပေးချေမှု',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextField(
                                key: const Key('receive_paid_now_field'),
                                controller: _paidNowController,
                                onChanged: (_) => setState(() {}),
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: tr('ယခုပေးချေငွေ (ကျပ်)'),
                                  prefixIcon: const Icon(
                                    Icons.payments_outlined,
                                    size: 20,
                                  ),
                                ),
                              ),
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
                                          ? 'Pay full (${formatMmk(batchTotal)})'
                                          : 'အပြည့်ပေး (${formatMmk(batchTotal)})',
                                    ),
                                    onPressed: () {
                                      _paidNowController.text =
                                          batchTotal.toString();
                                      setState(() {});
                                    },
                                  ),
                                  ActionChip(
                                    avatar: const Icon(
                                      Icons.schedule_outlined,
                                      size: 16,
                                      color: PosColors.warning,
                                    ),
                                    label: const Text('အကြွေး (0)'),
                                    onPressed: () {
                                      _paidNowController.text = '0';
                                      setState(() {});
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (narrow) ...[
                                _buildPaymentMethodDropdown(
                                  value: _paymentMethod,
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _paymentMethod = v);
                                    }
                                  },
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _refController,
                                  decoration: InputDecoration(
                                    labelText: tr('ပြေစာအမှတ်'),
                                    isDense: true,
                                  ),
                                ),
                              ] else
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildPaymentMethodDropdown(
                                        value: _paymentMethod,
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => _paymentMethod = v);
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: _refController,
                                        decoration: InputDecoration(
                                          labelText: tr('ပြေစာအမှတ်'),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              if (_paymentMethod == PaymentMethod.cash &&
                                  paidNow > 0) ...[
                                const SizedBox(height: 10),
                                _CashDrawerDeductToggle(
                                  switchKey: const Key(
                                    'receive_po_deduct_from_drawer_switch',
                                  ),
                                  value: _deductFromCashDrawer,
                                  amount: paidNow,
                                  onChanged: (v) => setState(
                                    () => _deductFromCashDrawer = v,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              TextField(
                                controller: _noteController,
                                decoration: InputDecoration(
                                  labelText: tr('မှတ်ချက်'),
                                  prefixIcon: Icon(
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
                  );
                },
              ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: PosColors.cardOf(context),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _PoSummaryChip(
                        label: english ? 'Total' : 'စုစုပေါင်း',
                        value: formatMmk(batchTotal),
                      ),
                      _PoSummaryChip(
                        label: english ? 'Paid' : 'ပေးငွေ',
                        value: formatMmk(paidNow),
                        valueColor: PosColors.isDark(context)
                            ? PosColors.darkPrimary
                            : PosColors.primaryDark,
                        backgroundColor: PosColors.primaryLightOf(
                          context,
                        ).withValues(alpha: 0.45),
                      ),
                      _PoSummaryChip(
                        label: apIncrease > 0
                            ? (english ? 'AP Due' : 'ပေးရန်ကျန်')
                            : (english ? 'Paid Full' : 'ရှင်းပြီး'),
                        value: formatMmk(apIncrease),
                        valueColor: apIncrease > 0
                            ? PosColors.danger
                            : PosColors.success,
                        backgroundColor: apIncrease > 0
                            ? PosColors.danger.withValues(alpha: 0.08)
                            : PosColors.success.withValues(alpha: 0.08),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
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
                        key: const Key('confirm_receive_po_button'),
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.task_alt_rounded, size: 18),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        label: Text(
                          _submitting
                              ? (english ? 'Receiving...' : 'လက်ခံနေသည်...')
                              : (english ? 'Receive Stock' : 'ကုန်အဝင်လက်ခံမည်'),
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
    );
  }
}
