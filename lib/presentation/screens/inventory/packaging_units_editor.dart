part of '../inventory_screen.dart';

class _VariantRowControllers {
  _VariantRowControllers({String initialRetail = '', String initialStock = '0'})
    : color = TextEditingController(),
      size = TextEditingController(),
      flavor = TextEditingController(),
      sku = TextEditingController(),
      barcode = TextEditingController(),
      retail = TextEditingController(text: initialRetail),
      wholesale = TextEditingController(),
      stock = TextEditingController(text: initialStock);

  final TextEditingController color;
  final TextEditingController size;
  final TextEditingController flavor;
  final TextEditingController sku;
  final TextEditingController barcode;
  final TextEditingController retail;
  final TextEditingController wholesale;
  final TextEditingController stock;
  final Map<int, TextEditingController> pkgPrices = {};
  final Set<int> manualPkgPriceIndices = {};

  TextEditingController pkgPriceControllerFor(int pkgIndex) {
    return pkgPrices.putIfAbsent(pkgIndex, TextEditingController.new);
  }

  int? autoPkgPriceFor(double? conversion) {
    final r = int.tryParse(retail.text.trim());
    if (r == null || r <= 0 || conversion == null || conversion <= 0) {
      return null;
    }
    return (r * conversion).round();
  }

  void syncAutoPkgPrice(int pkgIndex, double? conversion) {
    if (manualPkgPriceIndices.contains(pkgIndex)) return;
    final computed = autoPkgPriceFor(conversion);
    if (computed != null) {
      final ctrl = pkgPriceControllerFor(pkgIndex);
      final next = computed.toString();
      if (ctrl.text != next) {
        ctrl.text = next;
      }
    }
  }

  void removePkgIndex(int removedIndex) {
    pkgPrices.remove(removedIndex)?.dispose();
    manualPkgPriceIndices.remove(removedIndex);
    final shiftedPrices = <int, TextEditingController>{};
    for (final entry in pkgPrices.entries) {
      final nextKey = entry.key > removedIndex ? entry.key - 1 : entry.key;
      shiftedPrices[nextKey] = entry.value;
    }
    pkgPrices
      ..clear()
      ..addAll(shiftedPrices);
    final shiftedManual = manualPkgPriceIndices
        .map((k) => k > removedIndex ? k - 1 : k)
        .toSet();
    manualPkgPriceIndices
      ..clear()
      ..addAll(shiftedManual);
  }

  void dispose() {
    color.dispose();
    size.dispose();
    flavor.dispose();
    sku.dispose();
    barcode.dispose();
    retail.dispose();
    wholesale.dispose();
    stock.dispose();
    for (final c in pkgPrices.values) {
      c.dispose();
    }
  }
}

class _PackagingUnitRowControllers {
  _PackagingUnitRowControllers({
    this.id,
    String unitName = 'ဖာ',
    String conversion = '24',
    String price = '',
    bool? priceManuallyEdited,
  }) : unitName = TextEditingController(text: unitName),
       conversion = TextEditingController(text: conversion),
       price = TextEditingController(text: price),
       priceManuallyEdited = priceManuallyEdited ?? price.trim().isNotEmpty;

  final String? id;
  final TextEditingController unitName;
  final TextEditingController conversion;
  final TextEditingController price;
  bool priceManuallyEdited;

  int? autoPriceFor(int? baseRetailPrice) {
    if (baseRetailPrice == null || baseRetailPrice <= 0) return null;
    final conv = double.tryParse(conversion.text.trim());
    if (conv == null || conv <= 0) return null;
    return (baseRetailPrice * conv).round();
  }

  void syncAutoPrice(int? baseRetailPrice) {
    if (priceManuallyEdited) return;
    final computed = autoPriceFor(baseRetailPrice);
    if (computed != null) {
      final next = computed.toString();
      if (price.text != next) {
        price.text = next;
      }
    }
  }

  void dispose() {
    unitName.dispose();
    conversion.dispose();
    price.dispose();
  }
}

class _PackagingUnitsEditor extends StatelessWidget {
  const _PackagingUnitsEditor({
    required this.rows,
    required this.baseUnitName,
    required this.english,
    required this.addButtonKey,
    required this.onAdd,
    required this.onRemove,
    required this.onChanged,
    this.baseRetailPrice,
    this.businessType = StoreBusinessType.general,
    this.dense = false,
    this.hidePriceField = false,
  });

  final List<_PackagingUnitRowControllers> rows;
  final String baseUnitName;
  final bool english;
  final Key addButtonKey;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;
  final VoidCallback onChanged;
  final int? baseRetailPrice;
  final StoreBusinessType businessType;

  /// Compact one-line rows with short labels (used by the edit dialog).
  final bool dense;

  /// When true (e.g. product has variants with per-variant carton prices),
  /// omits the shared carton price input here.
  final bool hidePriceField;

  Widget _denseRow(int i) {
    final r = rows[i];
    final autoPrice = r.autoPriceFor(baseRetailPrice);
    return Padding(
      padding: EdgeInsets.only(bottom: i == rows.length - 1 ? 0 : 8),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: TextField(
              controller: r.unitName,
              onChanged: (_) => onChanged(),
              decoration: InputDecoration(
                labelText: english ? 'Unit' : 'ယူနစ်',
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: TextField(
              controller: r.conversion,
              onChanged: (_) {
                r.syncAutoPrice(baseRetailPrice);
                onChanged();
              },
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: english ? 'Qty' : 'အရေအတွက်',
                suffixText: baseUnitName,
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 5,
            child: TextField(
              controller: r.price,
              onChanged: (v) {
                r.priceManuallyEdited = v.trim().isNotEmpty;
                onChanged();
              },
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: english ? 'Price' : 'ဈေး',
                hintText: autoPrice != null
                    ? autoPrice.toString()
                    : (english ? 'Auto' : 'အလို'),
                isDense: true,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: english ? 'Remove' : 'ဖယ်ရှားမည်',
            onPressed: () => onRemove(i),
            icon: const Icon(
              Icons.delete_outline,
              size: 20,
              color: PosColors.danger,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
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
              const Icon(
                Icons.inventory_2_outlined,
                size: 18,
                color: PosColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      businessType.packagingSectionTitle(english: english),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!dense)
                      Text(
                        businessType.packagingSectionSubtitle(
                          baseUnitName,
                          english: english,
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          color: PosColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              TextButton.icon(
                key: addButtonKey,
                onPressed: onAdd,
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  businessType.packagingAddButtonLabel(english: english),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: PosColors.isDark(context)
                      ? PosColors.darkPrimary
                      : PosColors.primaryDark,
                  backgroundColor: PosColors.primaryLightOf(
                    context,
                  ).withValues(alpha: 0.65),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          if (rows.isNotEmpty && dense) ...[
            const SizedBox(height: 10),
            ...List.generate(rows.length, _denseRow),
          ],
          if (rows.isNotEmpty && !dense) ...[
            const SizedBox(height: 10),
            ...List.generate(rows.length, (i) {
              final r = rows[i];
              final unitLabel = r.unitName.text.trim().isEmpty
                  ? businessType.defaultPackagingUnitName
                  : r.unitName.text.trim();
              return Container(
                margin: EdgeInsets.only(bottom: i == rows.length - 1 ? 0 : 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: r.unitName,
                            onChanged: (_) => onChanged(),
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Unit name (e.g. Carton, Pack)'
                                  : 'ယူနစ်အမည် (ဥပမာ - ဖာ၊ ကတ်)',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: english ? 'Remove' : 'ဖယ်ရှားမည်',
                          onPressed: () => onRemove(i),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: PosColors.danger,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: r.conversion,
                      onChanged: (_) {
                        r.syncAutoPrice(baseRetailPrice);
                        onChanged();
                      },
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: english
                            ? '$baseUnitName inside 1 $unitLabel'
                            : '၁ $unitLabel တွင် ပါဝင်သော $baseUnitName',
                        suffixText: baseUnitName,
                        isDense: true,
                      ),
                    ),
                    if (hidePriceField) ...[
                      const SizedBox(height: 6),
                      Text(
                        english
                            ? 'Set $unitLabel selling price per variant above.'
                            : '$unitLabel ရောင်းဈေးကို အပေါ်ရှိ Variant တစ်ခုချင်းစီတွင် သတ်မှတ်နိုင်ပါသည်။',
                        style: const TextStyle(
                          fontSize: 11,
                          color: PosColors.textSecondary,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 10),
                      Builder(
                        builder: (_) {
                          final autoPrice = r.autoPriceFor(baseRetailPrice);
                          return TextField(
                            key: Key('pkg_unit_price_field_$i'),
                            controller: r.price,
                            onChanged: (v) {
                              r.priceManuallyEdited = v.trim().isNotEmpty;
                              onChanged();
                            },
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: english
                                  ? 'Selling price for 1 $unitLabel (MMK)'
                                  : '၁ $unitLabel ရောင်းဈေး (ကျပ်)',
                              hintText: autoPrice != null
                                  ? formatMmk(autoPrice)
                                  : (english
                                        ? 'Auto-calculated from retail price'
                                        : 'လက်လီဈေးမှ အလိုအလျောက် တွက်မည်'),
                              isDense: true,
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _NameInputDialog extends StatefulWidget {
  const _NameInputDialog({
    required this.title,
    required this.label,
    required this.fieldKey,
    required this.confirmKey,
  });

  final String title;
  final String label;
  final Key fieldKey;
  final Key confirmKey;

  @override
  State<_NameInputDialog> createState() => _NameInputDialogState();
}

class _NameInputDialogState extends State<_NameInputDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'အမည် ထည့်ပါ။');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        key: widget.fieldKey,
        controller: _controller,
        autofocus: true,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(labelText: widget.label, errorText: _error),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('ပယ်ဖျက်'),
        ),
        FilledButton(
          key: widget.confirmKey,
          onPressed: _submit,
          child: const Text('ဖန်တီးမည်'),
        ),
      ],
    );
  }
}

class _VariantTag extends StatelessWidget {
  const _VariantTag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PosColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: PosColors.textPrimary,
        ),
      ),
    );
  }
}
