part of '../inventory_screen.dart';

class _AddVariantResult {
  const _AddVariantResult({
    required this.variant,
    this.baseColor,
    this.baseSize,
    this.baseFlavor,
  });

  final ProductVariantDraft variant;
  final String? baseColor;
  final String? baseSize;
  final String? baseFlavor;
}

class _AddVariantDialog extends ConsumerStatefulWidget {
  const _AddVariantDialog({required this.baseProduct});
  final Product baseProduct;

  @override
  ConsumerState<_AddVariantDialog> createState() => _AddVariantDialogState();
}

class _AddVariantDialogState extends ConsumerState<_AddVariantDialog> {
  final _baseColorController = TextEditingController();
  final _baseSizeController = TextEditingController();
  final _baseFlavorController = TextEditingController();
  final _colorController = TextEditingController();
  final _sizeController = TextEditingController();
  final _flavorController = TextEditingController();
  final _skuController = TextEditingController();
  final _barcodeController = TextEditingController();
  late final TextEditingController _retailController;
  late final TextEditingController _wholesaleController;
  final _stockController = TextEditingController(text: '0');
  String? _error;

  @override
  void initState() {
    super.initState();
    _retailController = TextEditingController(
      text: widget.baseProduct.defaultUnit.retailPrice.toString(),
    );
    _wholesaleController = TextEditingController(
      text: widget.baseProduct.defaultUnit.wholesalePrice.toString(),
    );
  }

  @override
  void dispose() {
    _baseColorController.dispose();
    _baseSizeController.dispose();
    _baseFlavorController.dispose();
    _colorController.dispose();
    _sizeController.dispose();
    _flavorController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _retailController.dispose();
    _wholesaleController.dispose();
    _stockController.dispose();
    super.dispose();
  }

  void _submit(bool english) {
    final draft = ProductVariantDraft(
      sku: _skuController.text.trim(),
      barcode: _barcodeController.text.trim(),
      color: _colorController.text.trim(),
      size: _sizeController.text.trim(),
      flavor: _flavorController.text.trim(),
      retailPrice: int.tryParse(_retailController.text.trim()) ?? -1,
      wholesalePrice: int.tryParse(_wholesaleController.text.trim()),
      initialStock: double.tryParse(_stockController.text.trim()) ?? 0,
    );
    if (!draft.hasAttributes) {
      setState(
        () => _error = english
            ? 'Please enter at least one attribute (color, size, or flavor).'
            : 'အရောင်၊ ဆိုဒ် သို့မဟုတ် အရသာ အနည်းဆုံး ၁ ခု ထည့်သွင်းပါ။',
      );
      return;
    }
    if (draft.retailPrice < 0) {
      setState(
        () => _error = english
            ? 'Please enter a valid retail price.'
            : 'မှန်ကန်သော လက်လီဈေး ထည့်သွင်းပါ။',
      );
      return;
    }
    Navigator.of(context).pop(
      _AddVariantResult(
        variant: draft,
        baseColor: _baseColorController.text.trim(),
        baseSize: _baseSizeController.text.trim(),
        baseFlavor: _baseFlavorController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final businessType = ref.watch(shopBusinessConfigProvider).businessType;
    final colorLabel = businessType.colorAttributeLabel(english: english);
    final sizeLabel = businessType.sizeAttributeLabel(english: english);
    final thirdLabel = businessType.thirdAttributeLabel(english: english);
    final needsBaseMeta = widget.baseProduct.variant == null;
    final baseUnit = widget.baseProduct.baseUnitName;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english ? 'Add New Variant' : 'Variant အသစ်ထည့်ရန်',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.baseProduct.displayGroupName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              if (needsBaseMeta) ...[
                const SizedBox(height: 12),
                Text(
                  english
                      ? 'Existing product attribute (optional)'
                      : 'မူရင်းပစ္စည်း၏ Variant အချက်အလက် (ထည့်လိုပါက)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _baseColorController,
                        decoration: InputDecoration(
                          labelText: colorLabel,
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseSizeController,
                        decoration: InputDecoration(
                          labelText: sizeLabel,
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseFlavorController,
                        decoration: InputDecoration(
                          labelText: thirdLabel,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text(
                english ? 'New Variant Details' : 'Variant အသစ် အချက်အလက်',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: PosColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_color_field'),
                      controller: _colorController,
                      decoration: InputDecoration(
                        labelText: colorLabel,
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_size_field'),
                      controller: _sizeController,
                      decoration: InputDecoration(
                        labelText: sizeLabel,
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_flavor_field'),
                      controller: _flavorController,
                      decoration: InputDecoration(
                        labelText: thirdLabel,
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
                    child: TextField(
                      key: const Key('add_variant_barcode_field'),
                      controller: _barcodeController,
                      decoration: InputDecoration(
                        labelText: english
                            ? 'Barcode (optional)'
                            : 'ဘားကုဒ် (ထည့်လိုပါက)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_sku_field'),
                      controller: _skuController,
                      decoration: InputDecoration(
                        labelText: english ? 'SKU (auto)' : 'SKU (အလိုအလျောက်)',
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
                    child: TextField(
                      key: const Key('add_variant_retail_field'),
                      controller: _retailController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: english ? 'Retail price *' : 'လက်လီဈေး *',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_wholesale_field'),
                      controller: _wholesaleController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: english ? 'Wholesale price' : 'လက်ကားဈေး',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('add_variant_stock_field'),
                controller: _stockController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: english
                      ? 'Initial stock ($baseUnit)'
                      : 'ကနဦး Stock ($baseUnit)',
                  isDense: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
                    key: const Key('confirm_add_variant_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _submit(english),
                    child: const Text('သိမ်းဆည်းမည်'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
