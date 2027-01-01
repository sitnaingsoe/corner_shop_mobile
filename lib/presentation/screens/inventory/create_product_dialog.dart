part of '../inventory_screen.dart';

class _CreateProductDialog extends ConsumerStatefulWidget {
  const _CreateProductDialog({this.canEditCost = false});

  final bool canEditCost;

  @override
  ConsumerState<_CreateProductDialog> createState() =>
      _CreateProductDialogState();
}

class _CreateProductDialogState extends ConsumerState<_CreateProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _skuController = TextEditingController();
  final _nameController = TextEditingController();
  late String _unitName;

  @override
  void initState() {
    super.initState();
    final businessType = ref.read(shopBusinessConfigProvider).businessType;
    final units = ref.read(catalogNotifierProvider).unitsFor(businessType);
    _unitName = units.contains(businessType.defaultBaseUnit)
        ? businessType.defaultBaseUnit
        : (units.isNotEmpty ? units.first : businessType.defaultBaseUnit);
  }
  final _retailController = TextEditingController();
  final _wholesaleController = TextEditingController();
  final _costController = TextEditingController(text: '0');
  final _barcodeController = TextEditingController();
  final _stockController = TextEditingController(text: '0');
  final _brandController = TextEditingController();
  final _warrantyController = TextEditingController(text: '0');
  final _dimensionsController = TextEditingController();
  String? _categoryId;
  String? _photoBase64;
  bool _hasVariants = false;
  bool _showMore = false;
  final List<_VariantRowControllers> _variantRows = [];
  final List<_PackagingUnitRowControllers> _pkgRows = [];
  String? _variantError;

  @override
  void dispose() {
    _skuController.dispose();
    _nameController.dispose();
    _retailController.dispose();
    _wholesaleController.dispose();
    _costController.dispose();
    _barcodeController.dispose();
    _stockController.dispose();
    _brandController.dispose();
    _warrantyController.dispose();
    _dimensionsController.dispose();
    for (final row in _variantRows) {
      row.dispose();
    }
    for (final row in _pkgRows) {
      row.dispose();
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
        fieldKey: const Key('new_unit_name_field'),
        confirmKey: const Key('confirm_new_unit_button'),
      ),
    );
    if (name == null || !mounted) return;
    final result = await ref
        .read(catalogNotifierProvider.notifier)
        .createUnit(businessType: businessType, name: name);
    if (!mounted) return;
    if (result.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.error!)));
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
        fieldKey: Key('new_category_name_field'),
        confirmKey: Key('confirm_new_category_button'),
      ),
    );
    if (name == null || !mounted) return;
    final result = await ref
        .read(catalogNotifierProvider.notifier)
        .createCategory(name);
    if (!mounted) return;
    if (result.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result.error!)));
      return;
    }
    setState(() => _categoryId = result.category!.id);
  }

  void _syncVariantRowPkgPrices(_VariantRowControllers row) {
    for (var p = 0; p < _pkgRows.length; p++) {
      final conv = double.tryParse(_pkgRows[p].conversion.text.trim());
      row.syncAutoPkgPrice(p, conv);
    }
  }

  void _syncAllVariantPkgPrices() {
    for (final row in _variantRows) {
      _syncVariantRowPkgPrices(row);
    }
  }

  void _toggleVariants(bool enabled) {
    setState(() {
      _hasVariants = enabled;
      _variantError = null;
      if (enabled && _variantRows.isEmpty) {
        final v1 = _VariantRowControllers(
          initialRetail: _retailController.text.trim(),
        );
        final v2 = _VariantRowControllers(
          initialRetail: _retailController.text.trim(),
        );
        _syncVariantRowPkgPrices(v1);
        _syncVariantRowPkgPrices(v2);
        _variantRows.add(v1);
        _variantRows.add(v2);
      } else if (enabled) {
        _syncAllVariantPkgPrices();
      }
    });
  }

  void _addVariantRow() {
    setState(() {
      final row = _VariantRowControllers(
        initialRetail: _retailController.text.trim(),
      );
      _syncVariantRowPkgPrices(row);
      _variantRows.add(row);
    });
  }

  void _removeVariantRow(int index) {
    if (_variantRows.length <= 1) return;
    setState(() {
      final removed = _variantRows.removeAt(index);
      removed.dispose();
    });
  }

  List<PackagingUnitInput>? _collectPackagingUnits() {
    final result = <PackagingUnitInput>[];
    for (var i = 0; i < _pkgRows.length; i++) {
      final r = _pkgRows[i];
      final uName = r.unitName.text.trim();
      final conv = double.tryParse(r.conversion.text.trim()) ?? 0;
      if (uName.isEmpty && conv == 0) continue;
      if (uName.isEmpty || uName.toLowerCase() == _unitName.trim().toLowerCase()) {
        setState(
          () => _variantError =
              'ဖာ/ကတ် ယူနစ်အမည်သည် လက်လီယူနစ် ($_unitName) နှင့် မတူရပါ။',
        );
        return null;
      }
      if (conv <= 1) {
        setState(
          () => _variantError =
              '၁ $uName တွင် ပါဝင်သော $_unitName အရေအတွက်သည် ၁ ထက် ကြီးရပါမည်။',
        );
        return null;
      }
      final priceText = r.price.text.trim();
      final price = priceText.isEmpty ? null : int.tryParse(priceText);
      result.add(
        PackagingUnitInput(
          id: r.id,
          unitName: uName,
          conversionToBase: conv,
          retailPrice: price,
          wholesalePrice: price,
        ),
      );
    }
    return result;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final pkgUnits = _collectPackagingUnits();
    if (pkgUnits == null) return;

    if (_hasVariants) {
      final drafts = <ProductVariantDraft>[];
      for (var i = 0; i < _variantRows.length; i++) {
        final r = _variantRows[i];
        List<PackagingUnitInput>? variantExtraUnits;
        if (pkgUnits.isNotEmpty) {
          variantExtraUnits = <PackagingUnitInput>[];
          for (var p = 0; p < pkgUnits.length; p++) {
            final basePkg = pkgUnits[p];
            final priceText = r.pkgPriceControllerFor(p).text.trim();
            int? variantPkgPrice;
            if (priceText.isNotEmpty) {
              variantPkgPrice = int.tryParse(priceText);
              if (variantPkgPrice == null || variantPkgPrice < 0) {
                setState(
                  () => _variantError =
                      'Variant #${i + 1} အတွက် ${basePkg.unitName} ဈေးနှုန်း မှန်ကန်စွာ ထည့်ပါ။',
                );
                return;
              }
            }
            variantExtraUnits.add(
              PackagingUnitInput(
                id: basePkg.id,
                unitName: basePkg.unitName,
                conversionToBase: basePkg.conversionToBase,
                retailPrice: variantPkgPrice,
                wholesalePrice: variantPkgPrice,
              ),
            );
          }
        }
        final draft = ProductVariantDraft(
          sku: r.sku.text.trim(),
          barcode: r.barcode.text.trim(),
          color: r.color.text.trim(),
          size: r.size.text.trim(),
          flavor: r.flavor.text.trim(),
          retailPrice: int.tryParse(r.retail.text.trim()) ?? -1,
          wholesalePrice: int.tryParse(r.wholesale.text.trim()),
          initialStock: double.tryParse(r.stock.text.trim()) ?? 0,
          extraUnits: variantExtraUnits,
        );
        if (!draft.hasAttributes) {
          setState(
            () => _variantError =
                'Variant #${i + 1} အတွက် Color၊ Size သို့မဟုတ် Flavor အနည်းဆုံး ၁ ခု ထည့်ပါ။',
          );
          return;
        }
        if (draft.retailPrice < 0) {
          setState(
            () => _variantError =
                'Variant #${i + 1} အတွက် လက်လီဈေး မှန်ကန်စွာ ထည့်ပါ။',
          );
          return;
        }
        drafts.add(draft);
      }

      Navigator.of(context).pop(
        CreateProductInput(
          name: _nameController.text.trim(),
          photoBase64: _photoBase64,
          baseUnitName: _unitName,
          retailPrice: drafts.first.retailPrice,
          categoryId: _categoryId,
          variants: drafts,
          extraUnits: pkgUnits,
          brand: _brandController.text.trim().isEmpty
              ? null
              : _brandController.text.trim(),
          warrantyMonths: int.tryParse(_warrantyController.text.trim()) ?? 0,
          dimensions: _dimensionsController.text.trim().isEmpty
              ? null
              : _dimensionsController.text.trim(),
        ),
      );
      return;
    }

    final retail = int.tryParse(_retailController.text.trim()) ?? 0;
    final wholesale = int.tryParse(_wholesaleController.text.trim());
    final cost = widget.canEditCost
        ? (int.tryParse(_costController.text.trim()) ?? 0)
        : 0;
    final stock = double.tryParse(_stockController.text.trim()) ?? 0;

    Navigator.of(context).pop(
      CreateProductInput(
        sku: _skuController.text.trim(),
        photoBase64: _photoBase64,
        name: _nameController.text.trim(),
        baseUnitName: _unitName,
        retailPrice: retail,
        wholesalePrice: wholesale,
        costPrice: cost,
        categoryId: _categoryId,
        barcode: _barcodeController.text.trim(),
        initialStock: stock,
        extraUnits: pkgUnits,
        brand: _brandController.text.trim().isEmpty
            ? null
            : _brandController.text.trim(),
        warrantyMonths: int.tryParse(_warrantyController.text.trim()) ?? 0,
        dimensions: _dimensionsController.text.trim().isEmpty
            ? null
            : _dimensionsController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final businessConfig = ref.watch(shopBusinessConfigProvider);
    final businessType = businessConfig.businessType;
    final features = businessConfig.features;
    final catalog = ref.watch(catalogNotifierProvider);
    final categories = catalog.categories;
    final validCategoryId =
        categories.any((c) => c.id == _categoryId) ? _categoryId : null;
    final shopUnits = catalog.unitsFor(businessType);
    final unitOptions = shopUnits.isNotEmpty
        ? shopUnits
        : <String>[businessType.defaultBaseUnit];
    final validUnitName =
        unitOptions.contains(_unitName) ? _unitName : unitOptions.first;
    if (validUnitName != _unitName) {
      _unitName = validUnitName;
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _hasVariants ? 560 : 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        english ? 'New Product' : 'ပစ္စည်းအသစ်',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () async {
                        final photo = await editProductPhoto(
                          context,
                          _photoBase64,
                        );
                        if (mounted && photo != null) {
                          setState(
                            () => _photoBase64 = photo.isEmpty ? null : photo,
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        children: [
                          ProductPhoto(
                            photoBase64: _photoBase64,
                            size: 54,
                            radius: 12,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: PosColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                size: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        key: const Key('create_product_name_field'),
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: english ? 'Product name *' : 'ပစ္စည်းအမည် *',
                          isDense: true,
                        ),
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? 'အမည်ထည့်ပါ' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'cat_${validCategoryId}_${categories.length}',
                        ),
                        initialValue: validCategoryId,
                        isExpanded: true,
                        menuMaxHeight: 280,
                        borderRadius: BorderRadius.circular(12),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        decoration: InputDecoration(
                          labelText: english ? 'Category' : 'အမျိုးအစား',
                          isDense: true,
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              english ? 'None' : 'မရွေးပါ',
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
                        onChanged: (v) => setState(() => _categoryId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      key: const Key('create_category_button'),
                      tooltip: english ? 'New category' : 'အမျိုးအစားအသစ်',
                      onPressed: _createCategory,
                      style: IconButton.styleFrom(
                        backgroundColor: PosColors.primaryLightOf(context),
                        foregroundColor: PosColors.isDark(context)
                            ? PosColors.darkPrimary
                            : PosColors.primaryDark,
                        minimumSize: const Size(42, 42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      key: const Key('manage_categories_button'),
                      tooltip: english
                          ? 'Manage categories'
                          : 'အမျိုးအစားများ စီမံရန်',
                      onPressed: () => showUnitsAndCategoriesDialog(
                        context,
                        initialTab: ManageCatalogTab.categories,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: PosColors.surfaceMutedOf(context),
                        foregroundColor: PosColors.textPrimaryOf(context),
                        side: BorderSide(color: PosColors.borderOf(context)),
                        minimumSize: const Size(42, 42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('unit_${validUnitName}_${unitOptions.length}'),
                        initialValue: validUnitName,
                        isExpanded: true,
                        dropdownColor: PosColors.cardOf(context),
                        menuMaxHeight: 280,
                        borderRadius: BorderRadius.circular(12),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                        decoration: InputDecoration(
                          labelText: english ? 'Unit *' : 'ယူနစ် *',
                          isDense: true,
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
                          if (v != null) setState(() => _unitName = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      key: const Key('create_unit_button'),
                      tooltip: english ? 'New unit' : 'ယူနစ်အသစ်',
                      onPressed: _createUnit,
                      style: IconButton.styleFrom(
                        backgroundColor: PosColors.primaryLightOf(context),
                        foregroundColor: PosColors.isDark(context)
                            ? PosColors.darkPrimary
                            : PosColors.primaryDark,
                        minimumSize: const Size(42, 42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      key: const Key('manage_units_button'),
                      tooltip:
                          english ? 'Manage units' : 'ယူနစ်များ စီမံရန်',
                      onPressed: () => showUnitsAndCategoriesDialog(
                        context,
                        initialTab: ManageCatalogTab.units,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: PosColors.surfaceMutedOf(context),
                        foregroundColor: PosColors.textPrimaryOf(context),
                        side: BorderSide(color: PosColors.borderOf(context)),
                        minimumSize: const Size(42, 42),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 18),
                    ),
                  ],
                ),
                if (!_hasVariants) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('create_product_retail_field'),
                          controller: _retailController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) {
                            final baseRetail = int.tryParse(
                              _retailController.text.trim(),
                            );
                            for (final row in _pkgRows) {
                              row.syncAutoPrice(baseRetail);
                            }
                            if (_pkgRows.isNotEmpty) {
                              setState(() {});
                            }
                          },
                          decoration: InputDecoration(
                            labelText: english ? 'Retail *' : 'လက်လီဈေး *',
                            isDense: true,
                          ),
                          validator: (v) {
                            final val = int.tryParse(v?.trim() ?? '');
                            if (val == null || val < 0) return 'ဈေးမှန်ထည့်ပါ';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          key: const Key('create_product_stock_field'),
                          controller: _stockController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: english ? 'Stock' : 'လက်ကျန်',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('create_product_wholesale_field'),
                          controller: _wholesaleController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: english ? 'Wholesale' : 'လက်ကားဈေး',
                            isDense: true,
                          ),
                        ),
                      ),
                      if (widget.canEditCost) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            key: const Key('create_product_cost_field'),
                            controller: _costController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: english ? 'Cost' : 'အရင်းဈေး',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                SwitchListTile.adaptive(
                  key: const Key('toggle_variants_mode'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _hasVariants,
                  onChanged: _toggleVariants,
                  title: Text(
                    english ? 'Variants' : 'Variant ခွဲမည်',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_hasVariants) ...[
                  const SizedBox(height: 6),
                  ...List.generate(_variantRows.length, (i) {
                    final r = _variantRows[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: PosColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Variant #${i + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: PosColors.primary,
                                ),
                              ),
                              const Spacer(),
                              if (_variantRows.length > 1)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: PosColors.danger,
                                  ),
                                  onPressed: () => _removeVariantRow(i),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: Key('variant_color_field_$i'),
                                  controller: r.color,
                                  decoration: InputDecoration(
                                    labelText: tr('အရောင်'),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_size_field_$i'),
                                  controller: r.size,
                                  decoration: InputDecoration(
                                    labelText: tr('ဆိုဒ်'),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_flavor_field_$i'),
                                  controller: r.flavor,
                                  decoration: InputDecoration(
                                    labelText: businessType.thirdAttributeLabel(
                                      english: english,
                                    ),
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: Key('variant_barcode_field_$i'),
                                  controller: r.barcode,
                                  decoration: const InputDecoration(
                                    labelText: 'Barcode *',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_sku_field_$i'),
                                  controller: r.sku,
                                  decoration: const InputDecoration(
                                    labelText: 'SKU',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: Key('variant_retail_field_$i'),
                                  controller: r.retail,
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) {
                                    _syncVariantRowPkgPrices(r);
                                    if (_pkgRows.isNotEmpty) {
                                      setState(() {});
                                    }
                                  },
                                  decoration: InputDecoration(
                                    labelText: english ? 'Retail *' : 'လက်လီ *',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_wholesale_field_$i'),
                                  controller: r.wholesale,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: english ? 'Wholesale' : 'လက်ကား',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  key: Key('variant_stock_field_$i'),
                                  controller: r.stock,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: english ? 'Stock' : 'လက်ကျန်',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_pkgRows.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            for (var p = 0; p < _pkgRows.length; p++) ...[
                              if (p > 0) const SizedBox(height: 8),
                              Builder(
                                builder: (_) {
                                  final pkgRow = _pkgRows[p];
                                  final pkgUnitLabel =
                                      pkgRow.unitName.text.trim().isEmpty
                                      ? businessType.defaultPackagingUnitName
                                      : pkgRow.unitName.text.trim();
                                  final conv = double.tryParse(
                                    pkgRow.conversion.text.trim(),
                                  );
                                  final autoPkg = r.autoPkgPriceFor(conv);
                                  final convText = conv != null && conv > 0
                                      ? ' (${formatQty(conv)} $_unitName)'
                                      : '';
                                  return TextField(
                                    key: Key('variant_${i}_pkg_price_$p'),
                                    controller: r.pkgPriceControllerFor(p),
                                    keyboardType: TextInputType.number,
                                    onChanged: (v) {
                                      if (v.trim().isEmpty) {
                                        r.manualPkgPriceIndices.remove(p);
                                      } else {
                                        r.manualPkgPriceIndices.add(p);
                                      }
                                      setState(() => _variantError = null);
                                    },
                                    decoration: InputDecoration(
                                      labelText: english
                                          ? '1 $pkgUnitLabel price$convText (MMK)'
                                          : '၁ $pkgUnitLabel ရောင်းဈေး$convText (ကျပ်)',
                                      hintText: autoPkg != null
                                          ? formatMmk(autoPkg)
                                          : (english
                                                ? 'Auto from retail'
                                                : 'လက်လီဈေးမှ အလိုအလျောက်'),
                                      isDense: true,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ],
                      ),
                    );
                  }),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const Key('add_variant_row_button'),
                      onPressed: _addVariantRow,
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('Variant ထပ်ထည့်မည်'),
                    ),
                  ),
                  if (_variantError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _variantError!,
                      style: const TextStyle(
                        color: PosColors.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 4),
                InkWell(
                  key: const Key('create_product_more_options_toggle'),
                  onTap: () => setState(() => _showMore = !_showMore),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          _showMore
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 20,
                          color: PosColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          english ? 'More options' : 'အသေးစိတ် ထပ်ထည့်မည်',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: PosColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showMore) ...[
                  const SizedBox(height: 6),
                  if (!_hasVariants) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: const Key('create_product_barcode_field'),
                            controller: _barcodeController,
                            decoration: InputDecoration(
                              labelText: english ? 'Barcode' : 'ဘားကုဒ်',
                              isDense: true,
                              suffixIcon: IconButton(
                                tooltip: tr('EAN-13 Barcode ထုတ်ရန်'),
                                icon: const Icon(Icons.auto_awesome, size: 18),
                                onPressed: () {
                                  final seq =
                                      DateTime.now().millisecondsSinceEpoch %
                                      1000000000;
                                  _barcodeController.text =
                                      BarcodeEncoder.generateInternalEan13(seq);
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            key: const Key('create_product_sku_field'),
                            controller: _skuController,
                            decoration: const InputDecoration(
                              labelText: 'SKU',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  _PackagingUnitsEditor(
                    rows: _pkgRows,
                    baseUnitName: _unitName,
                    baseRetailPrice: int.tryParse(
                      _retailController.text.trim(),
                    ),
                    english: english,
                    businessType: businessType,
                    hidePriceField: _hasVariants,
                    addButtonKey: const Key('create_add_packaging_unit_button'),
                    onAdd: () => setState(() {
                      final row = _PackagingUnitRowControllers(
                        unitName: businessType.defaultPackagingUnitName,
                        conversion: businessType.defaultPackagingConversion,
                      );
                      row.syncAutoPrice(
                        int.tryParse(_retailController.text.trim()),
                      );
                      _pkgRows.add(row);
                      if (_hasVariants) {
                        _syncAllVariantPkgPrices();
                      }
                      _variantError = null;
                    }),
                    onRemove: (i) => setState(() {
                      _pkgRows.removeAt(i).dispose();
                      for (final v in _variantRows) {
                        v.removePkgIndex(i);
                      }
                      _variantError = null;
                    }),
                    onChanged: () => setState(() {
                      if (_hasVariants) {
                        _syncAllVariantPkgPrices();
                      }
                      _variantError = null;
                    }),
                  ),
                  if (features.warranty || features.dimensions) ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      key: const Key('create_product_brand_field'),
                      controller: _brandController,
                      decoration: InputDecoration(
                        labelText: english ? 'Brand / Model' : 'တံဆိပ် / မော်ဒယ်',
                        isDense: true,
                      ),
                    ),
                  ],
                  if (features.warranty) ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      key: const Key('create_product_warranty_field'),
                      controller: _warrantyController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: english ? 'Warranty (months)' : 'အာမခံ (လ)',
                        isDense: true,
                      ),
                    ),
                  ],
                  if (features.dimensions) ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      key: const Key('create_product_dimensions_field'),
                      controller: _dimensionsController,
                      decoration: InputDecoration(
                        labelText: english ? 'Dimensions' : 'အတိုင်းအတာ',
                        isDense: true,
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('မလုပ်တော့ပါ'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('create_product_submit_button'),
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('သိမ်းဆည်းမည်'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
