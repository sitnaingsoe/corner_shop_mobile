part of '../purchase_management_view.dart';

class _QuickPackagingUnitDialog extends ConsumerStatefulWidget {
  const _QuickPackagingUnitDialog({required this.product});

  final Product product;

  @override
  ConsumerState<_QuickPackagingUnitDialog> createState() =>
      _QuickPackagingUnitDialogState();
}

class _QuickPackagingUnitDialogState
    extends ConsumerState<_QuickPackagingUnitDialog> {
  static const _countPresets = [6, 10, 12, 24, 30, 48];

  late Product _product;
  ProductUnit? _editingUnit;
  bool _changed = false;

  late final TextEditingController _unitNameController;
  late final TextEditingController _conversionController;
  final _sellingPriceController = TextEditingController();
  bool _saving = false;
  String? _error;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _product = widget.product;
    final businessType = ref.read(shopBusinessConfigProvider).businessType;
    _unitNameController = TextEditingController(
      text: businessType.defaultPackagingUnitName,
    );
    _conversionController = TextEditingController(
      text: businessType.defaultPackagingConversion,
    );
  }

  @override
  void dispose() {
    _unitNameController.dispose();
    _conversionController.dispose();
    _sellingPriceController.dispose();
    super.dispose();
  }

  void _startEdit(ProductUnit unit) {
    setState(() {
      _editingUnit = unit;
      _unitNameController.text = unit.unitName;
      _conversionController.text = formatQty(unit.conversionToBase);
      _sellingPriceController.text = unit.retailPrice > 0
          ? unit.retailPrice.toString()
          : '';
      _error = null;
      _statusMessage = null;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingUnit = null;
      _unitNameController.text = 'ဖာ';
      _conversionController.text = '24';
      _sellingPriceController.clear();
      _error = null;
      _statusMessage = null;
    });
  }

  Future<void> _confirmDelete(ProductUnit unit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('ယူနစ်ဖျက်မည်လား?'),
        content: Text(
          '"${unit.unitName}" (1=${formatQty(unit.conversionToBase)} ${_product.baseUnitName}) ယူနစ်ကို ဖျက်လိုက်ပါမည်။',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            child: const Text('ဖျက်မည်'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
      _statusMessage = null;
    });

    final res = await ref
        .read(inventoryNotifierProvider.notifier)
        .deletePackagingUnit(product: _product, unitId: unit.id);

    if (!mounted) return;
    if (res.error != null || res.product == null) {
      setState(() {
        _saving = false;
        _error = res.error ?? 'ယူနစ်ဖျက်မှု မအောင်မြင်ပါ။';
      });
      return;
    }

    setState(() {
      _saving = false;
      _product = res.product!;
      _changed = true;
      if (_editingUnit?.id == unit.id) {
        _editingUnit = null;
        _unitNameController.text = 'ဖာ';
        _conversionController.text = '24';
        _sellingPriceController.clear();
      }
      _statusMessage = '"${unit.unitName}" ယူနစ်ကို ဖျက်ပြီးပါပြီ';
    });
  }

  Future<void> _submit() async {
    final unitName = _unitNameController.text.trim();
    final conv = double.tryParse(_conversionController.text.trim()) ?? 0;
    final priceText = _sellingPriceController.text.trim();
    final price = priceText.isEmpty ? null : int.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price < 0)) {
      setState(() => _error = 'တစ်ဖာလုံး ရောင်းဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
      _statusMessage = null;
    });

    final res = await ref
        .read(inventoryNotifierProvider.notifier)
        .upsertPackagingUnit(
          product: _product,
          editingUnitId: _editingUnit?.id,
          unitName: unitName,
          conversionToBase: conv,
          retailPrice: price,
          wholesalePrice: price,
        );

    if (!mounted) return;
    if (res.error != null || res.product == null || res.unit == null) {
      setState(() {
        _saving = false;
        _error = res.error ?? 'ယူနစ်သိမ်းဆည်းမှု မအောင်မြင်ပါ။';
      });
      return;
    }

    Navigator.of(context).pop((product: res.product!, unit: res.unit!));
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final baseUnit = _product.baseUnitName;
    final secondaryUnits = _product.secondaryUnits;
    final isEditing = _editingUnit != null;
    final unitName = _unitNameController.text.trim().isEmpty
        ? 'ဖာ'
        : _unitNameController.text.trim();
    final conv = double.tryParse(_conversionController.text.trim()) ?? 0;
    final autoRetail = conv > 0
        ? (_product.defaultUnit.retailPrice * conv).round()
        : 0;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.inventory_2_outlined,
              title: english
                  ? '${_product.name} — Manage Units'
                  : '${_product.name} — ယူနစ်စီမံရန်',
              subtitle:
                  'ဖာ/ကတ် အဝယ်ယူနစ်များကို အသစ်ထည့်၊ ပြင်ဆင်၊ ဖျက်နိုင်သည်',
              onClose: () => Navigator.of(context).pop(
                _changed ? (product: _product, unit: null) : null,
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Existing units list
                    if (secondaryUnits.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              english
                                  ? 'Existing units (${secondaryUnits.length})'
                                  : 'ရှိပြီးသား ယူနစ်များ (${secondaryUnits.length})',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: PosColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...secondaryUnits.map((u) {
                              final selected = _editingUnit?.id == u.id;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? PosColors.primaryLight.withValues(
                                          alpha: 0.45,
                                        )
                                      : PosColors.surface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? PosColors.primary
                                        : PosColors.border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            u.unitName,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            english
                                                ? '1=${formatQty(u.conversionToBase)} $baseUnit · Sell: ${formatMmk(u.retailPrice)}'
                                                : '1=${formatQty(u.conversionToBase)} $baseUnit · ရောင်းဈေး: ${formatMmk(u.retailPrice)}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: PosColors.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      key: Key('edit_pkg_unit_${u.id}'),
                                      visualDensity: VisualDensity.compact,
                                      tooltip: tr('ပြင်ဆင်မည်'),
                                      onPressed: _saving
                                          ? null
                                          : () => _startEdit(u),
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 19,
                                        color: PosColors.primary,
                                      ),
                                    ),
                                    IconButton(
                                      key: Key('delete_pkg_unit_${u.id}'),
                                      visualDensity: VisualDensity.compact,
                                      tooltip: tr('ဖျက်မည်'),
                                      onPressed: _saving
                                          ? null
                                          : () => _confirmDelete(u),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 19,
                                        color: PosColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Add / Edit form card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isEditing
                              ? PosColors.primary.withValues(alpha: 0.45)
                              : PosColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isEditing
                                      ? (english
                                            ? 'Edit "${_editingUnit!.unitName}" unit'
                                            : '"${_editingUnit!.unitName}" ယူနစ် ပြင်ဆင်ရန်')
                                      : 'ယူနစ်အသစ် ထည့်ရန်',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                              if (isEditing)
                                TextButton(
                                  onPressed: _saving ? null : _cancelEdit,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text('အသစ်ထည့်ရန် ပြောင်း'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Builder(
                            builder: (context) {
                              final businessType =
                                  ref.watch(shopBusinessConfigProvider).businessType;
                              final shopUnits = ref
                                  .watch(catalogNotifierProvider)
                                  .unitsFor(businessType)
                                  .where(
                                    (u) =>
                                        u.trim().toLowerCase() !=
                                        _product.baseUnitName.trim().toLowerCase(),
                                  )
                                  .toList();
                              return Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: shopUnits.map((preset) {
                                  final selected =
                                      _unitNameController.text.trim() == preset;
                                  return ChoiceChip(
                                    label: Text(preset),
                                    selected: selected,
                                    onSelected: (_) {
                                      setState(() {
                                        _unitNameController.text = preset;
                                        if (preset == 'ဒါဇင်' && !isEditing) {
                                          _conversionController.text = '12';
                                        }
                                        _error = null;
                                      });
                                    },
                                  );
                                }).toList(),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            key: const Key('quick_pkg_unit_name_field'),
                            controller: _unitNameController,
                            onChanged: (_) => setState(() => _error = null),
                            decoration: InputDecoration(
                              labelText: tr(
                                'အဝယ်/ထုပ်ပိုး ယူနစ်အမည် (ဥပမာ - ဖာ၊ ကတ်)',
                              ),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('quick_pkg_conversion_field'),
                            controller: _conversionController,
                            onChanged: (_) => setState(() => _error = null),
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: english
                                  ? '"$baseUnit" inside 1 $unitName'
                                  : '၁ $unitName တွင် ပါဝင်သော "$baseUnit" အရေအတွက်',
                              isDense: true,
                              suffixText: baseUnit,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _countPresets.map((n) {
                              final selected =
                                  _conversionController.text.trim() ==
                                  n.toString();
                              return ActionChip(
                                label: Text('$n $baseUnit'),
                                backgroundColor: selected
                                    ? PosColors.primaryLight
                                    : null,
                                onPressed: () {
                                  setState(() {
                                    _conversionController.text = n.toString();
                                    _error = null;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('quick_pkg_price_field'),
                            controller: _sellingPriceController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Selling price for 1 $unitName (optional)'
                                  : '၁ $unitName လုံး ရောင်းဈေး (ထည့်လိုပါက)',
                              hintText: autoRetail > 0
                                  ? (english
                                        ? 'Auto ${formatMmk(autoRetail)} if blank'
                                        : 'မထည့်ပါက ${formatMmk(autoRetail)}')
                                  : null,
                              isDense: true,
                            ),
                          ),
                          if (conv > 1) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: PosColors.primaryLight.withValues(
                                  alpha: 0.45,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                english
                                    ? 'Rule: 1 $unitName = ${formatQty(conv)} $baseUnit\n'
                                          'Receiving 1 $unitName in a PO adds +${formatQty(conv)} $baseUnit to stock.'
                                    : 'သတ်မှတ်ချက်: ၁ $unitName = ${formatQty(conv)} $baseUnit\n'
                                          'PO မှ ၁ $unitName လက်ခံတိုင်း Stock ထဲသို့ +${formatQty(conv)} $baseUnit တိုးပါမည်။',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.primaryDark,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.success.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PosColors.success.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          _statusMessage!,
                          style: const TextStyle(
                            color: PosColors.success,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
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
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(
                            _changed ? (product: _product, unit: null) : null,
                          ),
                    child: Text(_changed ? 'ပြီးပြီ' : 'မလုပ်တော့ပါ'),
                  ),
                  FilledButton.icon(
                    key: const Key('confirm_quick_pkg_unit_button'),
                    onPressed: _saving ? null : _submit,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isEditing
                                ? Icons.save_outlined
                                : Icons.add_circle_outline_rounded,
                            size: 18,
                          ),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
                    label: Text(
                      _saving
                          ? 'သိမ်းနေသည်...'
                          : isEditing
                          ? 'ပြင်ဆင်သိမ်းဆည်းမည်'
                          : 'သတ်မှတ်မည်',
                    ),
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


class _SearchableProductPickerDialog extends ConsumerStatefulWidget {
  const _SearchableProductPickerDialog({
    required this.products,
    required this.addedProductIds,
  });

  final List<Product> products;
  final Set<String> addedProductIds;

  @override
  ConsumerState<_SearchableProductPickerDialog> createState() =>
      _SearchableProductPickerDialogState();
}

class _SearchableProductPickerDialogState
    extends ConsumerState<_SearchableProductPickerDialog> {
  final _searchController = TextEditingController();
  bool _lowStockOnly = false;
  final Set<String> _selectedIds = <String>{};
  final List<String> _selectedOrder = <String>[];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSelection(Product product) {
    setState(() {
      if (_selectedIds.contains(product.id)) {
        _selectedIds.remove(product.id);
        _selectedOrder.remove(product.id);
      } else {
        _selectedIds.add(product.id);
        _selectedOrder.add(product.id);
      }
    });
  }

  void _confirmSelection() {
    if (_selectedIds.isEmpty) return;
    final byId = {for (final p in widget.products) p.id: p};
    final result = <Product>[
      for (final id in _selectedOrder)
        if (byId.containsKey(id)) byId[id]!,
    ];
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final isDark = PosColors.isDark(context);
    final query = _searchController.text.trim().toLowerCase();
    final lowCount = widget.products
        .where((p) => p.stockOnHand <= 0 || p.isLowStock)
        .length;

    final filtered = widget.products.where((p) {
      if (_lowStockOnly && !(p.stockOnHand <= 0 || p.isLowStock)) {
        return false;
      }
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          p.sku.toLowerCase().contains(query) ||
          p.barcodes.any((b) => b.toLowerCase().contains(query));
    }).toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: PosColors.surfaceOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.add_shopping_cart_rounded,
              title: english ? 'Select Products' : 'ပစ္စည်းများ ရွေးချယ်ရန်',
              subtitle: english
                  ? 'Tap items to select multiple, then confirm'
                  : 'ပစ္စည်းများကို တစ်ခုထက်ပို၍ ရွေးချယ်ပြီး ထည့်သွင်းပါ',
              onClose: () => Navigator.of(context).pop(),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Container(
              color: PosColors.cardOf(context),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('po_product_search_field'),
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: english
                          ? 'Search name, SKU, or barcode...'
                          : 'အမည်၊ SKU သို့မဟုတ် ဘားကုဒ် ရိုက်ရှာပါ...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: query.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close, size: 18),
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: Text(
                          english
                              ? 'All (${widget.products.length})'
                              : 'အားလုံး (${widget.products.length})',
                        ),
                        selected: !_lowStockOnly,
                        backgroundColor: PosColors.surfaceMutedOf(context),
                        selectedColor: PosColors.primaryLightOf(context),
                        side: BorderSide(
                          color: !_lowStockOnly
                              ? PosColors.primary.withValues(alpha: 0.4)
                              : PosColors.borderOf(context),
                        ),
                        onSelected: (_) =>
                            setState(() => _lowStockOnly = false),
                      ),
                      ChoiceChip(
                        avatar: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: _lowStockOnly
                              ? PosColors.danger
                              : PosColors.warning,
                        ),
                        label: Text(
                          english
                              ? 'Low / Out ($lowCount)'
                              : 'Stock နည်း/ကုန် ($lowCount)',
                        ),
                        selected: _lowStockOnly,
                        backgroundColor: PosColors.surfaceMutedOf(context),
                        selectedColor: PosColors.danger.withValues(alpha: 0.16),
                        side: BorderSide(
                          color: _lowStockOnly
                              ? PosColors.danger.withValues(alpha: 0.45)
                              : PosColors.borderOf(context),
                        ),
                        onSelected: (_) => setState(() => _lowStockOnly = true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: _PurchaseEmptyState(
                          icon: Icons.search_off_rounded,
                          text: english
                              ? 'No matching products found.'
                              : 'ရှာဖွေထားသော ပစ္စည်း မတွေ့ပါ။',
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = filtered[index];
                        final isOut = p.stockOnHand <= 0;
                        final isLow = !isOut && p.isLowStock;
                        final alreadyAdded = widget.addedProductIds.contains(
                          p.id,
                        );
                        final isSelected = _selectedIds.contains(p.id);
                        final stockColor = isOut
                            ? PosColors.danger
                            : isLow
                            ? PosColors.warning
                            : (isDark
                                  ? PosColors.darkPrimary
                                  : PosColors.primaryDark);
                        final stockBg = isOut
                            ? PosColors.danger.withValues(alpha: 0.14)
                            : isLow
                            ? PosColors.warning.withValues(alpha: 0.14)
                            : PosColors.primaryLightOf(
                                context,
                              ).withValues(alpha: 0.6);

                        return Material(
                          color: isSelected
                              ? PosColors.primarySoftOf(context)
                              : PosColors.cardOf(context),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isSelected
                                  ? PosColors.primary
                                  : alreadyAdded
                                  ? PosColors.primary.withValues(alpha: 0.45)
                                  : PosColors.borderOf(context),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: Key('po_pick_product_${p.sku}'),
                            onTap: () => _toggleSelection(p),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 120),
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? PosColors.primary
                                          : PosColors.surfaceMutedOf(context),
                                      borderRadius: BorderRadius.circular(7),
                                      border: Border.all(
                                        color: isSelected
                                            ? PosColors.primary
                                            : PosColors.borderStrongOf(context),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: isSelected
                                        ? const Icon(
                                            Icons.check_rounded,
                                            size: 16,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                p.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: PosColors.textPrimary,
                                                ),
                                              ),
                                            ),
                                            if (alreadyAdded) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      PosColors.primaryLightOf(
                                                        context,
                                                      ),
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  english
                                                      ? 'In PO'
                                                      : 'ထည့်ပြီး',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: isDark
                                                        ? PosColors.darkPrimary
                                                        : PosColors.primaryDark,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${p.sku} · ${english ? 'Cost' : 'အရင်း'}: ${formatMmk(p.costPrice)} / ${p.baseUnitName}',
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
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: stockBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${formatQty(p.stockOnHand)} ${p.baseUnitName}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: stockColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Divider(height: 1, color: PosColors.borderOf(context)),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: PosColors.cardOf(context),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _selectedIds.isEmpty
                        ? Text(
                            english
                                ? 'No items selected'
                                : 'ပစ္စည်း မရွေးရသေးပါ',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PosColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        : Row(
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: PosColors.primaryLightOf(context),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    english
                                        ? '${_selectedIds.length} selected'
                                        : '${_selectedIds.length} မျိုး ရွေးပြီး',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? PosColors.darkPrimary
                                          : PosColors.primaryDark,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              TextButton(
                                onPressed: () => setState(() {
                                  _selectedIds.clear();
                                  _selectedOrder.clear();
                                }),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  minimumSize: Size.zero,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                ),
                                child: Text(english ? 'Clear' : 'ရှင်း'),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('po_picker_confirm_button'),
                    onPressed: _selectedIds.isEmpty ? null : _confirmSelection,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    label: Text(
                      _selectedIds.isEmpty
                          ? (english ? 'Add' : 'ထည့်မည်')
                          : (english
                                ? 'Add (${_selectedIds.length})'
                                : 'ထည့်မည် (${_selectedIds.length})'),
                    ),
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
