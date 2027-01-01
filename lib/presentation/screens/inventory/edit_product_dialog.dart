part of '../inventory_screen.dart';

class _EditProductDialog extends ConsumerStatefulWidget {
  const _EditProductDialog({
    required this.product,
    required this.canEditCost,
  });

  final Product product;
  final bool canEditCost;

  @override
  ConsumerState<_EditProductDialog> createState() => _EditProductDialogState();
}

class _EditProductDialogState extends ConsumerState<_EditProductDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _barcodeController;
  late final TextEditingController _retailController;
  late final TextEditingController _wholesaleController;
  late final TextEditingController _costController;
  late final TextEditingController _thresholdController;
  final List<_PackagingUnitRowControllers> _pkgRows = [];
  late String _unitName;
  String? _categoryId;
  String? _photoBase64;
  bool _photoChanged = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final baseUnit = p.defaultUnit;
    _tabController = TabController(length: 3, vsync: this);
    _nameController = TextEditingController(text: p.name);
    _skuController = TextEditingController(text: p.sku);
    _barcodeController = TextEditingController(text: p.barcodes.join(', '));
    _retailController = TextEditingController(
      text: baseUnit.retailPrice.toString(),
    );
    _wholesaleController = TextEditingController(
      text: baseUnit.wholesalePrice.toString(),
    );
    _costController = TextEditingController(text: p.costPrice.toString());
    _thresholdController = TextEditingController(
      text: formatQty(p.lowStockThreshold),
    );
    _unitName = p.baseUnitName.trim().isEmpty ? 'ခု' : p.baseUnitName.trim();
    _categoryId = p.categoryId;
    _photoBase64 = p.photoBase64;
    for (final u in p.secondaryUnits) {
      _pkgRows.add(
        _PackagingUnitRowControllers(
          id: u.id,
          unitName: u.unitName,
          conversion: formatQty(u.conversionToBase),
          price: u.retailPrice > 0 ? u.retailPrice.toString() : '',
        ),
      );
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _retailController.dispose();
    _wholesaleController.dispose();
    _costController.dispose();
    _thresholdController.dispose();
    for (final r in _pkgRows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _createUnit() async {
    final english = ref.read(appLanguageProvider) == AppLanguage.en;
    final businessType = ref.read(shopBusinessConfigProvider).businessType;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameInputDialog(
        title: 'ယူနစ်အသစ် ဖန်တီးရန်',
        label: businessType.baseUnitHint(english: english),
        fieldKey: const Key('edit_new_unit_name_field'),
        confirmKey: const Key('edit_confirm_new_unit_button'),
      ),
    );
    if (name == null || !mounted) return;
    final result = await ref
        .read(catalogNotifierProvider.notifier)
        .createUnit(businessType: businessType, name: name);
    if (!mounted) return;
    if (result.error != null) {
      setState(() => _errorText = result.error);
      return;
    }
    setState(() => _unitName = result.unitName!);
  }

  Future<void> _createCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _NameInputDialog(
        title: 'အမျိုးအစားအသစ် ဖန်တီးရန်',
        label: 'အမျိုးအစားအမည် (ဥပမာ - အချိုရည်၊ မုန့်)',
        fieldKey: Key('edit_new_category_name_field'),
        confirmKey: Key('edit_confirm_new_category_button'),
      ),
    );
    if (name == null || !mounted) return;
    final result = await ref
        .read(catalogNotifierProvider.notifier)
        .createCategory(name);
    if (!mounted) return;
    if (result.error != null) {
      setState(() => _errorText = result.error);
      return;
    }
    setState(() => _categoryId = result.category!.id);
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await pickProductPhoto();
      if (picked != null && mounted) {
        setState(() {
          _photoBase64 = picked;
          _photoChanged = true;
          _errorText = null;
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _errorText = 'ပုံဖိုင်ကို ဖတ်၍မရပါ။');
      }
    }
  }

  void _submit() {
    final english = ref.read(appLanguageProvider) == AppLanguage.en;
    final name = _nameController.text.trim();
    final sku = _skuController.text.trim();
    if (name.isEmpty) {
      _tabController.animateTo(0);
      setState(
        () => _errorText = english
            ? 'Enter a product name.'
            : 'ပစ္စည်းအမည် ထည့်သွင်းပါ။',
      );
      return;
    }
    if (sku.isEmpty) {
      _tabController.animateTo(0);
      setState(
        () => _errorText = english ? 'Enter a SKU.' : 'SKU ထည့်သွင်းပါ။',
      );
      return;
    }

    final retail = int.tryParse(_retailController.text.trim());
    if (retail == null || retail < 0) {
      _tabController.animateTo(1);
      setState(
        () => _errorText = english
            ? 'Enter a valid retail price.'
            : 'လက်လီဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။',
      );
      return;
    }
    final wholesaleText = _wholesaleController.text.trim();
    final wholesale = wholesaleText.isEmpty
        ? retail
        : int.tryParse(wholesaleText);
    if (wholesale == null || wholesale < 0) {
      _tabController.animateTo(1);
      setState(
        () => _errorText = english
            ? 'Enter a valid wholesale price.'
            : 'လက်ကားဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။',
      );
      return;
    }

    int? cost;
    if (widget.canEditCost) {
      cost = int.tryParse(_costController.text.trim());
      if (cost == null || cost < 0) {
        _tabController.animateTo(1);
        setState(
          () => _errorText = english
              ? 'Enter a valid cost price.'
              : 'အရင်းဈေး မှန်ကန်စွာ ထည့်သွင်းပါ။',
        );
        return;
      }
    }

    final threshold = double.tryParse(_thresholdController.text.trim());
    if (threshold == null || threshold < 0) {
      _tabController.animateTo(1);
      setState(
        () => _errorText = english
            ? 'Enter a valid low-stock threshold.'
            : 'Stock သတိပေးအဆင့် မှန်ကန်စွာ ထည့်သွင်းပါ။',
      );
      return;
    }

    final barcodes = _barcodeController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final pkgUnits = <PackagingUnitInput>[];
    for (final r in _pkgRows) {
      final uName = r.unitName.text.trim();
      final conv = double.tryParse(r.conversion.text.trim()) ?? 0;
      if (uName.isEmpty && conv == 0) continue;
      if (uName.isEmpty ||
          uName.toLowerCase() == _unitName.trim().toLowerCase()) {
        _tabController.animateTo(1);
        setState(
          () => _errorText = english
              ? 'Bulk unit name must differ from base unit ($_unitName).'
              : 'ဖာ/ကတ် ယူနစ်အမည်သည် လက်လီယူနစ် ($_unitName) နှင့် မတူရပါ။',
        );
        return;
      }
      if (conv <= 1) {
        _tabController.animateTo(1);
        setState(
          () => _errorText = english
              ? 'Qty per $uName must be greater than 1.'
              : '၁ $uName တွင် ပါဝင်သော $_unitName အရေအတွက်သည် ၁ ထက် ကြီးရပါမည်။',
        );
        return;
      }
      final priceText = r.price.text.trim();
      final price = priceText.isEmpty ? null : int.tryParse(priceText);
      pkgUnits.add(
        PackagingUnitInput(
          id: r.id,
          unitName: uName,
          conversionToBase: conv,
          retailPrice: price,
          wholesalePrice: price,
        ),
      );
    }

    Navigator.of(context).pop(
      UpdateProductInput(
        productId: widget.product.id,
        name: name,
        sku: sku,
        baseUnitName: _unitName,
        retailPrice: retail,
        wholesalePrice: wholesale,
        costPrice: cost,
        categoryId: _categoryId,
        barcodes: barcodes,
        lowStockThreshold: threshold,
        photoBase64: _photoBase64,
        updatePhoto: _photoChanged,
        extraUnits: pkgUnits,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final businessType = ref.watch(shopBusinessConfigProvider).businessType;
    final catalog = ref.watch(catalogNotifierProvider);
    final categories = catalog.categories;
    final validCategoryId =
        categories.any((c) => c.id == _categoryId) ? _categoryId : null;
    final unitOptions = <String>{
      ...catalog.unitsFor(businessType),
      if (_unitName.trim().isNotEmpty) _unitName.trim(),
    }.toList();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
              child: Row(
                children: [
                  const Icon(Icons.edit_outlined, color: PosColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english ? 'Edit Product' : 'ပစ္စည်းအချက်အလက် ပြင်ဆင်ရန်',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.product.sku,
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
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: PosColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: PosShadows.card,
                ),
                indicatorPadding: const EdgeInsets.all(4),
                labelColor: PosColors.primaryDark,
                unselectedLabelColor: PosColors.textSecondary,
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                tabs: [
                  Tab(
                    key: const Key('edit_product_tab_basic'),
                    text: english ? 'Basic' : 'အခြေခံ',
                  ),
                  Tab(
                    key: const Key('edit_product_tab_pricing'),
                    text: english ? 'Price & Stock' : 'ဈေးနှုန်း & Stock',
                  ),
                  Tab(
                    key: const Key('edit_product_tab_log'),
                    text: english ? 'Log' : 'မှတ်တမ်း',
                  ),
                ],
              ),
            ),
            if (_errorText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: PosColors.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: PosColors.danger,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            ProductPhoto(
                              photoBase64: _photoBase64,
                              size: 64,
                              radius: 12,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _pickPhoto,
                                    icon: const Icon(
                                      Icons.photo_library_outlined,
                                      size: 16,
                                    ),
                                    label: const Text('ပုံရွေးမည်'),
                                  ),
                                  if (_photoBase64 != null)
                                    TextButton.icon(
                                      onPressed: () => setState(() {
                                        _photoBase64 = null;
                                        _photoChanged = true;
                                      }),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 16,
                                      ),
                                      label: const Text('ပုံဖယ်မည်'),
                                      style: TextButton.styleFrom(
                                        foregroundColor: PosColors.danger,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          key: const Key('edit_product_name_field'),
                          controller: _nameController,
                          decoration: InputDecoration(
                            labelText: english
                                ? 'Product name *'
                                : 'ပစ္စည်းအမည် *',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('edit_product_sku_field'),
                          controller: _skuController,
                          decoration: InputDecoration(
                            labelText: english ? 'SKU *' : 'SKU ကုဒ် *',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String?>(
                                key: ValueKey(
                                  'edit_cat_${validCategoryId}_${categories.length}',
                                ),
                                initialValue: validCategoryId,
                                isExpanded: true,
                                menuMaxHeight: 280,
                                borderRadius: BorderRadius.circular(12),
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                ),
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Category'
                                      : 'အမျိုးအစား',
                                  prefixIcon: const Icon(
                                    Icons.category_outlined,
                                    size: 20,
                                  ),
                                ),
                                items: [
                                  DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text(
                                      english ? 'Uncategorized' : 'မသတ်မှတ်ပါ',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  ...categories.map(
                                    (c) => DropdownMenuItem<String?>(
                                      value: c.id,
                                      child: Text(
                                        c.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _categoryId = v),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 48,
                              child: IconButton.outlined(
                                tooltip: english
                                    ? 'New category'
                                    : 'အမျိုးအစားအသစ်',
                                onPressed: _createCategory,
                                icon: const Icon(Icons.add),
                              ),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              height: 48,
                              child: IconButton.outlined(
                                key: const Key('edit_manage_categories_button'),
                                tooltip: english
                                    ? 'Manage categories'
                                    : 'အမျိုးအစားများ စီမံရန်',
                                onPressed: () => showUnitsAndCategoriesDialog(
                                  context,
                                  initialTab: ManageCatalogTab.categories,
                                ),
                                icon: const Icon(Icons.tune_rounded, size: 18),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey(
                                  'edit_unit_${_unitName}_${unitOptions.length}',
                                ),
                                initialValue: _unitName,
                                isExpanded: true,
                                menuMaxHeight: 280,
                                borderRadius: BorderRadius.circular(12),
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                ),
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Base retail unit *'
                                      : 'လက်လီရောင်းသည့် အခြေခံယူနစ် *',
                                  prefixIcon: const Icon(
                                    Icons.straighten_outlined,
                                    size: 20,
                                  ),
                                ),
                                items: unitOptions
                                    .map(
                                      (u) => DropdownMenuItem<String>(
                                        value: u,
                                        child: Text(
                                          businessType.unitDisplayLabel(
                                            u,
                                            english: english,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _unitName = v);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 48,
                              child: IconButton.outlined(
                                tooltip: english ? 'New unit' : 'ယူနစ်အသစ်',
                                onPressed: _createUnit,
                                icon: const Icon(Icons.add),
                              ),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              height: 48,
                              child: IconButton.outlined(
                                key: const Key('edit_manage_units_button'),
                                tooltip: english
                                    ? 'Manage units'
                                    : 'ယူနစ်များ စီမံရန်',
                                onPressed: () => showUnitsAndCategoriesDialog(
                                  context,
                                  initialTab: ManageCatalogTab.units,
                                ),
                                icon: const Icon(Icons.tune_rounded, size: 18),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('edit_product_barcode_field'),
                          controller: _barcodeController,
                          decoration: InputDecoration(
                            labelText: english ? 'Barcodes' : 'ဘားကုဒ်များ',
                            hintText: english
                                ? 'Separate multiple with commas'
                                : 'ကော်မာခံပြီး အများအပြားထည့်နိုင်',
                          ),
                        ),
                      ],
                    ),
                  ),
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.primaryLight.withValues(
                              alpha: 0.5,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.inventory_2_outlined,
                                size: 18,
                                color: PosColors.primaryDark,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                english ? 'In stock' : 'လက်ကျန်',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: PosColors.textSecondary,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${formatQty(widget.product.stockOnHand)} ${widget.product.baseUnitName}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: PosColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          english
                              ? 'Price per $_unitName (MMK)'
                              : '၁ $_unitName ဈေးနှုန်း (ကျပ်)',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: PosColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('edit_product_retail_field'),
                                controller: _retailController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: english ? 'Retail *' : 'လက်လီ *',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                key: const Key('edit_product_wholesale_field'),
                                controller: _wholesaleController,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: english ? 'Wholesale' : 'လက်ကား',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            if (widget.canEditCost) ...[
                              Expanded(
                                child: TextField(
                                  key: const Key('edit_product_cost_field'),
                                  controller: _costController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: english ? 'Cost' : 'အရင်း',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: TextField(
                                key: const Key('edit_product_threshold_field'),
                                controller: _thresholdController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Low-stock alert'
                                      : 'သတိပေးအရေအတွက်',
                                  suffixText: _unitName,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _PackagingUnitsEditor(
                          rows: _pkgRows,
                          baseUnitName: _unitName,
                          baseRetailPrice: int.tryParse(
                            _retailController.text.trim(),
                          ),
                          english: english,
                          businessType: businessType,
                          dense: true,
                          addButtonKey: const Key(
                            'edit_add_packaging_unit_button',
                          ),
                          onAdd: () => setState(() {
                            final row = _PackagingUnitRowControllers(
                              unitName: businessType.defaultPackagingUnitName,
                              conversion:
                                  businessType.defaultPackagingConversion,
                            );
                            row.syncAutoPrice(
                              int.tryParse(_retailController.text.trim()),
                            );
                            _pkgRows.add(row);
                            _errorText = null;
                          }),
                          onRemove: (i) => setState(() {
                            _pkgRows.removeAt(i).dispose();
                            _errorText = null;
                          }),
                          onChanged: () => setState(() => _errorText = null),
                        ),
                      ],
                    ),
                  ),
                  _ProductLogContent(
                    productId: widget.product.id,
                    sku: widget.product.sku,
                    english: english,
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('edit_product_save_button'),
                    onPressed: _submit,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('သိမ်းဆည်းမည်'),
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
