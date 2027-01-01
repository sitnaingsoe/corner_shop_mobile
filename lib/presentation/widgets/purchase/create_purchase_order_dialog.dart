part of '../purchase_management_view.dart';

class _PoDraftLine {
  _PoDraftLine({
    required this.product,
    required this.unit,
    required double qty,
    required int unitCost,
  }) : qtyController = TextEditingController(text: formatQty(qty)),
       costController = TextEditingController(text: unitCost.toString());

  Product product;
  ProductUnit unit;
  final TextEditingController qtyController;
  final TextEditingController costController;

  double get qty => double.tryParse(qtyController.text.trim()) ?? 0;
  int get unitCost => int.tryParse(costController.text.trim()) ?? 0;
  int get lineTotal => (qty * unitCost).round();

  void dispose() {
    qtyController.dispose();
    costController.dispose();
  }
}

class CreatePurchaseOrderDialog extends ConsumerStatefulWidget {
  const CreatePurchaseOrderDialog({super.key, this.initialSupplierId});

  final String? initialSupplierId;

  @override
  ConsumerState<CreatePurchaseOrderDialog> createState() =>
      _CreatePurchaseOrderDialogState();
}

class _CreatePurchaseOrderDialogState
    extends ConsumerState<CreatePurchaseOrderDialog> {
  String? _supplierId;
  final List<_PoDraftLine> _lines = [];
  bool _receiveImmediately = true;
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
    final suppliers = ref.read(purchaseNotifierProvider).suppliers;
    if (widget.initialSupplierId != null &&
        suppliers.any((s) => s.id == widget.initialSupplierId)) {
      _supplierId = widget.initialSupplierId;
    } else if (suppliers.isNotEmpty) {
      _supplierId = suppliers.first.id;
    }
  }

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    _paidNowController.dispose();
    _refController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _addProduct(Product p) {
    final unit = p.preferredPurchaseUnit ?? p.defaultUnit;
    final defaultCost = (p.costPrice * unit.conversionToBase).round();
    final defaultQty = unit.conversionToBase > 1 ? 1.0 : 10.0;
    _lines.add(
      _PoDraftLine(
        product: p,
        unit: unit,
        qty: defaultQty,
        unitCost: defaultCost,
      ),
    );
  }

  Future<void> _openQuickPackagingUnitDialog(int lineIndex) async {
    final line = _lines[lineIndex];
    final result =
        await showDialog<({Product product, ProductUnit? unit})>(
          context: context,
          builder: (_) => _QuickPackagingUnitDialog(product: line.product),
        );
    if (result == null || !mounted) return;
    setState(() {
      final newProd = result.product;
      for (final l in _lines) {
        if (l.product.id == newProd.id) {
          l.product = newProd;
          final stillExists = newProd.units.any((u) => u.id == l.unit.id);
          if (!stillExists) {
            final fallback = newProd.defaultUnit;
            l.unit = fallback;
            l.costController.text =
                (newProd.costPrice * fallback.conversionToBase)
                    .round()
                    .toString();
          } else {
            l.unit = newProd.units.firstWhere((u) => u.id == l.unit.id);
          }
        }
      }
      if (result.unit != null) {
        final selectedUnit = result.unit!;
        line.unit = selectedUnit;
        line.costController.text =
            (newProd.costPrice * selectedUnit.conversionToBase)
                .round()
                .toString();
      }
    });
  }

  int get _grandTotal => _lines.fold<int>(0, (sum, l) => sum + l.lineTotal);

  Future<void> _quickAddSupplier() async {
    final created = await showDialog<Supplier>(
      context: context,
      builder: (_) => const SupplierFormDialog(),
    );
    if (created != null && mounted) {
      setState(() => _supplierId = created.id);
    }
  }

  Future<void> _openProductPicker(List<Product> products) async {
    final addedIds = _lines.map((l) => l.product.id).toSet();
    final picked = await showDialog<List<Product>>(
      context: context,
      builder: (_) => _SearchableProductPickerDialog(
        products: products,
        addedProductIds: addedIds,
      ),
    );
    if (picked != null && picked.isNotEmpty && mounted) {
      setState(() {
        for (final p in picked) {
          _addProduct(p);
        }
      });
    }
  }

  Future<void> _submit() async {
    if (_supplierId == null) {
      setState(() => _error = 'Supplier ရွေးချယ်ပါ။');
      return;
    }
    if (_lines.isEmpty) {
      setState(() => _error = 'ပစ္စည်း အနည်းဆုံး ၁ မျိုး ထည့်သွင်းပါ။');
      return;
    }
    final inputs = <CreatePurchaseOrderItemInput>[];
    for (final l in _lines) {
      if (l.qty <= 0) {
        setState(() => _error = '${l.product.name} အရေအတွက် 0 ထက် ကြီးရပါမည်။');
        return;
      }
      if (l.unitCost < 0) {
        setState(() => _error = '${l.product.name} အရင်းဈေး 0 ထက် မနည်းရပါ။');
        return;
      }
      inputs.add(
        CreatePurchaseOrderItemInput(
          productId: l.product.id,
          unitId: l.unit.id,
          qty: l.qty,
          unitCost: l.unitCost,
        ),
      );
    }

    final paidNow = _receiveImmediately
        ? (int.tryParse(_paidNowController.text.trim()) ?? 0)
        : 0;
    if (paidNow < 0 || (_receiveImmediately && paidNow > _grandTotal)) {
      setState(
        () => _error =
            'ပေးငွေသည် စုစုပေါင်း (${formatMmk(_grandTotal)}) ထက် မကျော်ရပါ။',
      );
      return;
    }

    final costChanges = <_PoCostChangeInfo>[];
    for (final l in _lines) {
      final originalUnitCost = (l.product.costPrice * l.unit.conversionToBase)
          .round();
      if (l.unitCost != originalUnitCost) {
        costChanges.add(
          _PoCostChangeInfo(
            productName: l.product.name,
            unitName: l.unit.unitName,
            originalUnitCost: originalUnitCost,
            newUnitCost: l.unitCost,
            retailUnitPrice: l.unit.retailPrice,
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

    setState(() {
      _submitting = true;
      _error = null;
    });

    final res = await ref
        .read(purchaseNotifierProvider.notifier)
        .createPurchaseOrder(
          supplierId: _supplierId!,
          items: inputs,
          note: _noteController.text.trim(),
          receiveImmediately: _receiveImmediately,
          paidNow: paidNow,
          paymentMethod: _paymentMethod,
          referenceNo: _refController.text.trim(),
          deductFromCashDrawer: _deductFromCashDrawer,
        );

    if (!mounted) return;
    if (res.error != null) {
      setState(() {
        _submitting = false;
        _error = res.error;
      });
      return;
    }
    Navigator.of(context).pop(res.order);
  }

  Widget _buildLineItemCard(
    int idx,
    _PoDraftLine line,
    bool narrow,
    bool english,
  ) {
    final isBulk = line.unit.conversionToBase > 1;
    final recvBase = line.qty * line.unit.conversionToBase;
    final perBaseIncomingCost = isBulk && line.unit.conversionToBase > 0
        ? (line.unitCost / line.unit.conversionToBase).round()
        : line.unitCost;
    final originalUnitCost = (line.product.costPrice * line.unit.conversionToBase)
        .round();
    final costChangeInfo = _PoCostChangeInfo(
      productName: line.product.name,
      unitName: line.unit.unitName,
      originalUnitCost: originalUnitCost,
      newUnitCost: line.unitCost,
      retailUnitPrice: line.unit.retailPrice,
    );

    final seenUnitIds = <String>{};
    final uniqueUnits = <ProductUnit>[
      for (final u in line.product.units)
        if (seenUnitIds.add(u.id)) u,
    ];
    final selectedUnitId = uniqueUnits.any((u) => u.id == line.unit.id)
        ? line.unit.id
        : (uniqueUnits.isNotEmpty ? uniqueUnits.first.id : null);

    final unitField = DropdownButtonFormField<String>(
      key: ValueKey(
        '${line.product.id}_${selectedUnitId}_${uniqueUnits.length}',
      ),
      initialValue: selectedUnitId,
      isExpanded: true,
      isDense: true,
      dropdownColor: PosColors.cardOf(context),
      borderRadius: BorderRadius.circular(14),
      menuMaxHeight: 300,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: PosColors.textSecondary,
      ),
      decoration: _poDropdownDecoration(
        context: context,
        labelText: tr('အဝယ်ယူနစ်'),
        isDense: true,
      ),
      selectedItemBuilder: (context) => uniqueUnits
          .map(
            (u) => Align(
              alignment: Alignment.centerLeft,
              child: Text(
                u.isBase
                    ? '${u.unitName} (${english ? 'Retail' : 'လက်လီ'})'
                    : '${u.unitName} (1=${formatQty(u.conversionToBase)})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textPrimary,
                ),
              ),
            ),
          )
          .toList(),
      items: uniqueUnits
          .map(
            (u) => DropdownMenuItem(
              value: u.id,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      u.unitName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: u.id == selectedUnitId
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: u.isBase
                          ? PosColors.surfaceMuted
                          : PosColors.primaryLight.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      u.isBase
                          ? (english ? 'Retail' : 'လက်လီ')
                          : '1=${formatQty(u.conversionToBase)} ${line.product.baseUnitName}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: u.isBase
                            ? PosColors.textSecondary
                            : PosColors.primaryDark,
                      ),
                    ),
                  ),
                  if (u.id == selectedUnitId) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: PosColors.primary,
                    ),
                  ],
                ],
              ),
            ),
          )
          .toList(),
      onChanged: (unitId) {
        if (unitId == null) return;
        final nextUnit = uniqueUnits.firstWhere((u) => u.id == unitId);
        setState(() {
          line.unit = nextUnit;
          line.costController.text =
              (line.product.costPrice * nextUnit.conversionToBase)
                  .round()
                  .toString();
        });
      },
    );

    final qtyField = TextField(
      key: Key('po_line_qty_$idx'),
      controller: line.qtyController,
      onChanged: (_) => setState(() {}),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: english
            ? 'Qty (${line.unit.unitName})'
            : 'အရေအတွက် (${line.unit.unitName})',
        isDense: true,
      ),
    );

    final costField = TextField(
      key: Key('po_line_cost_$idx'),
      controller: line.costController,
      onChanged: (_) => setState(() {}),
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: english
            ? 'Cost / ${line.unit.unitName} (MMK)'
            : '၁ ${line.unit.unitName} အရင်း (ကျပ်)',
        isDense: true,
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PosColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: PosColors.cardOf(context),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: PosColors.borderOf(context)),
                ),
                child: Text(
                  '${idx + 1}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.product.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${line.product.sku} · ${formatQty(line.product.stockOnHand)} ${line.product.baseUnitName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PosColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (_lines.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('ဖယ်ရှားမည်'),
                  onPressed: () {
                    setState(() {
                      _lines.removeAt(idx).dispose();
                    });
                  },
                  icon: const Icon(
                    Icons.delete_outline,
                    color: PosColors.danger,
                    size: 20,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: Key('po_add_pkg_unit_$idx'),
              onPressed: () => _openQuickPackagingUnitDialog(idx),
              icon: const Icon(Icons.add_box_outlined, size: 15),
              label: Text(english ? 'Units' : 'ယူနစ်များ'),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: PosColors.isDark(context)
                    ? PosColors.darkPrimary
                    : PosColors.primaryDark,
                backgroundColor: PosColors.primaryLightOf(
                  context,
                ).withValues(alpha: 0.65),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (narrow) ...[
            unitField,
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: qtyField),
                const SizedBox(width: 8),
                Expanded(child: costField),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(flex: 3, child: unitField),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: qtyField),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: costField),
              ],
            ),
          if (costChangeInfo.hasChange) ...[
            const SizedBox(height: 8),
            _PoCostChangeBadge(info: costChangeInfo, english: english),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (isBulk)
                Text(
                  '+${formatQty(recvBase)} ${line.product.baseUnitName} (${formatMmk(perBaseIncomingCost)}/${line.product.baseUnitName})',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.primaryDark,
                  ),
                ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: PosColors.cardOf(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PosColors.borderOf(context)),
                ),
                child: Text(
                  formatMmk(line.lineTotal),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.isDark(context)
                        ? PosColors.darkPrimary
                        : PosColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final suppliers = ref.watch(
      purchaseNotifierProvider.select((s) => s.suppliers),
    );
    final products = ref.watch(
      catalogNotifierProvider.select((s) => s.products),
    );
    final narrow = (MediaQuery.sizeOf(context).width - 28).clamp(0, 680) < 520;
    final total = _grandTotal;
    final paidNow = _receiveImmediately
        ? (int.tryParse(_paidNowController.text.trim()) ?? 0)
        : 0;
    final apIncrease = (total - paidNow).clamp(0, total);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      insetAnimationDuration: Duration.zero,
      backgroundColor: PosColors.surfaceOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.add_shopping_cart_rounded,
              title: english ? 'New Purchase Order' : 'အဝယ်အော်ဒါ အသစ်',
              onClose: () => Navigator.of(context).pop(),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Expanded(
              child: RepaintBoundary(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Step 1: Supplier
                        _PoStepSection(
                          step: '1',
                          title: 'Supplier',
                          child: Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: const Key('po_supplier_dropdown'),
                                  initialValue: _supplierId,
                                  isExpanded: true,
                                  dropdownColor: PosColors.cardOf(context),
                                  borderRadius: BorderRadius.circular(14),
                                  menuMaxHeight: 340,
                                  itemHeight: 54,
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: PosColors.textSecondary,
                                  ),
                                  decoration: _poDropdownDecoration(
                                    context: context,
                                    labelText: 'Supplier',
                                    prefixIcon: const Icon(
                                      Icons.storefront_outlined,
                                      size: 20,
                                      color: PosColors.primary,
                                    ),
                                  ),
                                  selectedItemBuilder: (context) => suppliers
                                      .map(
                                        (s) => Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            s.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: PosColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  items: suppliers
                                      .map(
                                        (s) => DropdownMenuItem(
                                          value: s.id,
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 32,
                                                height: 32,
                                                decoration: BoxDecoration(
                                                  color: s.id == _supplierId
                                                      ? PosColors.primaryLight
                                                      : PosColors.surfaceMuted,
                                                  borderRadius:
                                                      BorderRadius.circular(9),
                                                ),
                                                child: Icon(
                                                  Icons.storefront_outlined,
                                                  size: 17,
                                                  color: s.id == _supplierId
                                                      ? PosColors.primaryDark
                                                      : PosColors.textSecondary,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      s.name,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            s.id == _supplierId
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                        color: PosColors
                                                            .textPrimary,
                                                      ),
                                                    ),
                                                    if ((s.phone ?? '')
                                                        .trim()
                                                        .isNotEmpty)
                                                      Text(
                                                        s.phone!.trim(),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 11,
                                                          color: PosColors
                                                              .textMuted,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              if (s.payableBalance > 0) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: PosColors.danger
                                                        .withValues(
                                                          alpha: 0.1,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    'AP: ${formatMmk(s.payableBalance)}',
                                                    style: const TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: PosColors.danger,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              if (s.id == _supplierId) ...[
                                                const SizedBox(width: 6),
                                                const Icon(
                                                  Icons.check_rounded,
                                                  size: 18,
                                                  color: PosColors.primary,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) =>
                                      setState(() => _supplierId = v),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                tooltip: tr('Supplier အသစ်ထည့်'),
                                onPressed: _quickAddSupplier,
                                icon: const Icon(Icons.add_business_outlined),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Step 2: Items
                        _PoStepSection(
                          step: '2',
                          title: english
                              ? 'Items (${_lines.length})'
                              : 'ပစ္စည်းများ (${_lines.length})',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (products.isNotEmpty) ...[
                                Material(
                                  color: PosColors.surfaceMutedOf(context),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(
                                      color: PosColors.borderOf(context),
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    key: const Key('po_add_product_dropdown'),
                                    onTap: () => _openProductPicker(products),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.search_rounded,
                                            color: PosColors.primary,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              english
                                                  ? 'Search & select products (name, SKU, barcode)...'
                                                  : 'ပစ္စည်းများ ရှာဖွေရွေးချယ်ရန် (အမည်၊ SKU၊ ဘားကုဒ်)...',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: PosColors.textSecondary,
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
                                              color: PosColors.primaryLightOf(
                                                context,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.add,
                                                  size: 14,
                                                  color:
                                                      PosColors.isDark(context)
                                                      ? PosColors.darkPrimary
                                                      : PosColors.primaryDark,
                                                ),
                                                const SizedBox(width: 2),
                                                Text(
                                                  english ? 'Add' : 'ထည့်',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        PosColors.isDark(
                                                          context,
                                                        )
                                                        ? PosColors.darkPrimary
                                                        : PosColors.primaryDark,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (_lines.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 16),
                                  child: _PurchaseEmptyState(
                                    icon: Icons.inventory_2_outlined,
                                    text: 'အပေါ်မှ ပစ္စည်းရွေးပြီး ထည့်သွင်းပါ',
                                  ),
                                )
                              else
                                ...List.generate(
                                  _lines.length,
                                  (idx) => _buildLineItemCard(
                                    idx,
                                    _lines[idx],
                                    narrow,
                                    english,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Step 3: Receive mode & payment
                        _PoStepSection(
                          step: '3',
                          title: english
                              ? 'Receive & Payment'
                              : 'လက်ခံမှုနှင့် ငွေပေးချေမှု',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Material(
                                color: _receiveImmediately
                                    ? PosColors.primaryLightOf(
                                        context,
                                      ).withValues(alpha: 0.45)
                                    : PosColors.surfaceMutedOf(context),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: _receiveImmediately
                                        ? PosColors.primary.withValues(
                                            alpha: 0.45,
                                          )
                                        : PosColors.borderOf(context),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: SwitchListTile.adaptive(
                                  key: const Key(
                                    'po_receive_immediately_switch',
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 2,
                                  ),
                                  title: Text(
                                    english
                                        ? 'Receive stock immediately'
                                        : 'တစ်ခါတည်း Stock လက်ခံမည်',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  value: _receiveImmediately,
                                  onChanged: (v) =>
                                      setState(() => _receiveImmediately = v),
                                ),
                              ),
                              if (_receiveImmediately) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  key: const Key('po_paid_now_field'),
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
                                            ? 'Pay full (${formatMmk(total)})'
                                            : 'အပြည့်ပေး (${formatMmk(total)})',
                                      ),
                                      onPressed: () {
                                        _paidNowController.text =
                                            total.toString();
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
                                              setState(
                                                () => _paymentMethod = v,
                                              );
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
                                      'po_deduct_from_drawer_switch',
                                    ),
                                    value: _deductFromCashDrawer,
                                    amount: paidNow,
                                    onChanged: (v) => setState(
                                      () => _deductFromCashDrawer = v,
                                    ),
                                  ),
                                ],
                              ],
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
                        value: formatMmk(total),
                        valueColor: PosColors.textPrimary,
                      ),
                      if (_receiveImmediately) ...[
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
                        key: const Key('submit_po_button'),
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
                            : Icon(
                                _receiveImmediately
                                    ? Icons.inventory_rounded
                                    : Icons.send_rounded,
                                size: 18,
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        label: Text(
                          _submitting
                              ? (english ? 'Saving...' : 'သိမ်းနေသည်...')
                              : _receiveImmediately
                              ? (english ? 'Create & Receive' : 'လက်ခံသိမ်းမည်')
                              : (english ? 'Create PO' : 'အော်ဒါတင်မည်'),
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
