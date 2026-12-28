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

  void _submit() {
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
        () =>
            _error = 'အရောင်၊ ဆိုဒ် သို့မဟုတ် အရသာ အနည်းဆုံး ၁ ခု ထည့်သွင်းပါ။',
      );
      return;
    }
    if (draft.retailPrice < 0) {
      setState(() => _error = 'မှန်ကန်သော လက်လီဈေး ထည့်သွင်းပါ။');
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
    final needsBaseMeta = widget.baseProduct.variant == null;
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
              Text(
                '${widget.baseProduct.displayGroupName} - Variant အသစ်ထည့်ရန်',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (needsBaseMeta) ...[
                const SizedBox(height: 10),
                const Text(
                  'မူရင်းပစ္စည်းအတွက် Variant အချက်အလက် (ထည့်လိုပါက)',
                  style: TextStyle(
                    fontSize: 12,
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
                          labelText: tr('မူရင်း Color'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseSizeController,
                        decoration: InputDecoration(
                          labelText: tr('မူရင်း Size'),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _baseFlavorController,
                        decoration: InputDecoration(
                          labelText: tr('မူရင်း Flavor'),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Variant အသစ် အချက်အလက်',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_color_field'),
                      controller: _colorController,
                      decoration: InputDecoration(
                        labelText: businessType.colorAttributeLabel(
                          english: english,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_size_field'),
                      controller: _sizeController,
                      decoration: InputDecoration(
                        labelText: businessType.sizeAttributeLabel(
                          english: english,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_flavor_field'),
                      controller: _flavorController,
                      decoration: InputDecoration(
                        labelText: businessType.thirdAttributeLabel(
                          english: english,
                        ),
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
                      decoration: const InputDecoration(labelText: 'Barcode *'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_sku_field'),
                      controller: _skuController,
                      decoration: const InputDecoration(
                        labelText: 'SKU (Auto)',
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
                        labelText: tr('လက်လီဈေး *'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_wholesale_field'),
                      controller: _wholesaleController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: tr('လက်ကားဈေး')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('add_variant_stock_field'),
                      controller: _stockController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr('ကနဦး Stock'),
                      ),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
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
                    onPressed: _submit,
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
