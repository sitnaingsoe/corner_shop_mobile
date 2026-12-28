import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/barcode_label_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/utils/barcode_generator.dart';
import '../providers/auth_provider.dart';
import '../providers/catalog_provider.dart';
import '../providers/printer_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'printable_barcode_label_widget.dart';
import 'printer_settings_dialog.dart';

Future<void> showBarcodeLabelPrintDialog(
  BuildContext context, {
  Product? initialProduct,
  List<BarcodeLabelItem>? initialBatch,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => BarcodeLabelPrintDialog(
      initialProduct: initialProduct,
      initialBatch: initialBatch,
    ),
  );
}

class BarcodeLabelPrintDialog extends ConsumerStatefulWidget {
  const BarcodeLabelPrintDialog({
    super.key,
    this.initialProduct,
    this.initialBatch,
  });

  final Product? initialProduct;
  final List<BarcodeLabelItem>? initialBatch;

  @override
  ConsumerState<BarcodeLabelPrintDialog> createState() =>
      _BarcodeLabelPrintDialogState();
}

class _BarcodeLabelPrintDialogState
    extends ConsumerState<BarcodeLabelPrintDialog> {
  final List<BarcodeLabelItem> _items = [];
  int _previewIndex = 0;

  LabelSize _labelSize = LabelSize.mm40x30;
  BarcodeSymbology _symbology = BarcodeSymbology.code128;
  LabelPrinterLanguage _printerLanguage = LabelPrinterLanguage.tspl;
  BarcodeLabelPriceMode _priceMode = BarcodeLabelPriceMode.retail;
  bool _showShopName = true;
  bool _showSku = true;
  bool _isSavingBarcode = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialBatch != null && widget.initialBatch!.isNotEmpty) {
      _items.addAll(widget.initialBatch!);
    } else if (widget.initialProduct != null) {
      _items.add(_toLabelItem(widget.initialProduct!));
    } else {
      final products = ref.read(catalogNotifierProvider).products;
      if (products.isNotEmpty) {
        _items.add(_toLabelItem(products.first));
      }
    }

    // Default to EAN-13 if the first barcode is already valid 13-digit EAN-13.
    if (_items.isNotEmpty &&
        BarcodeEncoder.isValidEan13(_items.first.barcodeValue)) {
      _symbology = BarcodeSymbology.ean13;
    }

    Future.microtask(() {
      ref.read(printerNotifierProvider.notifier).loadConnected();
    });
  }

  BarcodeLabelItem _toLabelItem(Product p, {int copies = 1}) {
    final preferredBarcode =
        p.barcodes.isNotEmpty && p.barcodes.first.trim().isNotEmpty
        ? p.barcodes.first.trim()
        : p.sku;
    return BarcodeLabelItem(
      productId: p.id,
      productName: p.name,
      sku: p.sku,
      barcodeValue: preferredBarcode,
      unitName: p.defaultUnit.unitName,
      retailPrice: p.defaultUnit.retailPrice,
      wholesalePrice: p.defaultUnit.wholesalePrice,
      copies: copies,
    );
  }

  void _addProductToQueue(Product p) {
    final existingIdx = _items.indexWhere((i) => i.productId == p.id);
    setState(() {
      if (existingIdx >= 0) {
        final existing = _items[existingIdx];
        _items[existingIdx] = existing.copyWith(copies: existing.copies + 1);
        _previewIndex = existingIdx;
      } else {
        _items.add(_toLabelItem(p));
        _previewIndex = _items.length - 1;
      }
    });
  }

  Future<void> _generateAndAssignBarcode(int index) async {
    if (_isSavingBarcode) return;
    final item = _items[index];
    final allProducts = ref.read(catalogNotifierProvider).products;
    final existingCodes = <String>[
      ...allProducts.expand((p) => p.barcodes),
      ..._items.map((i) => i.barcodeValue),
    ];
    final generated = BarcodeEncoder.generateUniqueInternalEan13(existingCodes);

    setState(() => _isSavingBarcode = true);
    try {
      await ref
          .read(catalogNotifierProvider.notifier)
          .addProductBarcode(productId: item.productId, barcode: generated);
      if (!mounted) return;
      setState(() {
        _items[index] = item.copyWith(barcodeValue: generated);
        _symbology = BarcodeSymbology.ean13;
        _previewIndex = index;
      });
      _showToast(
        'Barcode အသစ် ($generated) ကို ${item.productName} တွင် သိမ်းဆည်းပြီးပါပြီ',
      );
    } on PosException catch (e) {
      if (!mounted) return;
      _showToast(e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showToast(
        'Barcode သိမ်းဆည်းရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။ ထပ်မံကြိုးစားပါ။',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSavingBarcode = false);
    }
  }

  Future<void> _editBarcodeCode(int index) async {
    final item = _items[index];
    final ctrl = TextEditingController(text: item.barcodeValue);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${item.productName} Barcode ပြင်ဆင်ရန်'),
        content: TextField(
          key: const Key('edit_label_barcode_field'),
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Barcode (သို့) SKU',
            hintText: 'ဥပမာ - 2000001000017 သို့မဟုတ် ITEM-001',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('မလုပ်တော့ပါ'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('အသုံးပြုမည်'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated == null || updated.isEmpty || !mounted) return;
    setState(() {
      _items[index] = item.copyWith(barcodeValue: updated);
      _previewIndex = index;
    });
  }

  Future<void> _printLabels() async {
    final shopName =
        ref.read(authNotifierProvider).session?.shop.name ?? 'Corner Shop';
    final config = BarcodeLabelPrintConfig(
      shopName: shopName,
      labelSize: _labelSize,
      symbology: _symbology,
      printerLanguage: _printerLanguage,
      priceMode: _priceMode,
      showShopName: _showShopName,
      showSku: _showSku,
    );

    final err = await ref
        .read(printerNotifierProvider.notifier)
        .printBarcodeLabels(items: _items, config: config);
    if (!mounted) return;
    if (err != null) {
      _showToast(err, isError: true);
      return;
    }
    final total = _items.fold<int>(0, (sum, i) => sum + i.copies);
    _showToast('Barcode စတစ်ကာ $total ခု Print ပို့ပြီးပါပြီ');
    Navigator.of(context).pop();
  }

  void _showToast(String msg, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? PosColors.danger : PosColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalogProducts = ref.watch(catalogNotifierProvider).products;
    final printerState = ref.watch(printerNotifierProvider);
    final shopName =
        ref.watch(authNotifierProvider).session?.shop.name ?? 'Corner Shop';

    if (_previewIndex >= _items.length) {
      _previewIndex = _items.isEmpty ? 0 : _items.length - 1;
    }

    final previewItem = _items.isEmpty ? null : _items[_previewIndex];
    final config = BarcodeLabelPrintConfig(
      shopName: shopName,
      labelSize: _labelSize,
      symbology: _symbology,
      printerLanguage: _printerLanguage,
      priceMode: _priceMode,
      showShopName: _showShopName,
      showSku: _showSku,
    );
    final totalCopies = _items.fold<int>(0, (sum, i) => sum + i.copies);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 740),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.qr_code_2,
                      color: PosColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Barcode စတစ်ကာ ဖန်တီး & Print ထုတ်ခြင်း',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Thermal Label Printer (TSPL) နှင့် 58mm/80mm ESC/POS ပံ့ပိုးမှု',
                          style: TextStyle(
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
            const Divider(height: 1, color: PosColors.border),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Live Label Preview
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: PosColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: PosColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'စတစ်ကာ နမူနာ (${_labelSize.label} • ${_labelSize.widthPx}×${_labelSize.heightPx}px)',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.textSecondary,
                                ),
                              ),
                              if (previewItem != null)
                                Text(
                                  '${_previewIndex + 1} / ${_items.length}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: PosColors.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (previewItem == null)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 28),
                              child: Text(
                                'ပစ္စည်းတစ်ခု ရွေးချယ်ပါ',
                                style: TextStyle(
                                  color: PosColors.textSecondary,
                                ),
                              ),
                            )
                          else
                            Center(
                              child: Container(
                                key: const Key('barcode_label_preview_box'),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: PosColors.textSecondary.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.06,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: SizedBox(
                                  width: 240,
                                  height:
                                      240 *
                                      (_labelSize.heightPx /
                                          _labelSize.widthPx),
                                  child: FittedBox(
                                    fit: BoxFit.contain,
                                    child: PrintableBarcodeLabelWidget(
                                      item: previewItem,
                                      config: config,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Label Settings
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: 195,
                          child: DropdownButtonFormField<LabelSize>(
                            key: const Key('label_size_dropdown'),
                            initialValue: _labelSize,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'စတစ်ကာ အရွယ်အစား',
                              isDense: true,
                            ),
                            items: LabelSize.values
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(
                                      s.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _labelSize = v);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 195,
                          child: DropdownButtonFormField<BarcodeSymbology>(
                            key: const Key('label_symbology_dropdown'),
                            initialValue: _symbology,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Barcode အမျိုးအစား',
                              isDense: true,
                            ),
                            items: BarcodeSymbology.values
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(
                                      s.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _symbology = v);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 215,
                          child: DropdownButtonFormField<LabelPrinterLanguage>(
                            key: const Key('label_printer_protocol_dropdown'),
                            initialValue: _printerLanguage,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Printer စနစ်',
                              isDense: true,
                            ),
                            items: LabelPrinterLanguage.values
                                .map(
                                  (l) => DropdownMenuItem(
                                    value: l,
                                    child: Text(
                                      l.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _printerLanguage = v);
                              }
                            },
                          ),
                        ),
                        SizedBox(
                          width: 195,
                          child: DropdownButtonFormField<BarcodeLabelPriceMode>(
                            key: const Key('label_price_mode_dropdown'),
                            initialValue: _priceMode,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'ဈေးနှုန်း ဖော်ပြမှု',
                              isDense: true,
                            ),
                            items: BarcodeLabelPriceMode.values
                                .map(
                                  (m) => DropdownMenuItem(
                                    value: m,
                                    child: Text(
                                      m.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _priceMode = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      children: [
                        FilterChip(
                          label: const Text('ဆိုင်အမည် ထည့်မည်'),
                          selected: _showShopName,
                          onSelected: (v) => setState(() => _showShopName = v),
                        ),
                        FilterChip(
                          label: const Text('SKU ဖော်ပြမည်'),
                          selected: _showSku,
                          onSelected: (v) => setState(() => _showSku = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Add Product to Label Queue
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Print ထုတ်မည့် ပစ္စည်းများ',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (catalogProducts.isNotEmpty)
                          SizedBox(
                            width: 220,
                            child: DropdownButtonFormField<String>(
                              key: const Key('label_add_product_dropdown'),
                              initialValue: null,
                              isExpanded: true,
                              hint: const Text(
                                '+ ပစ္စည်းထပ်ထည့်ရန်',
                                overflow: TextOverflow.ellipsis,
                              ),
                              isDense: true,
                              items: catalogProducts
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p.id,
                                      child: Text(
                                        p.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (id) {
                                if (id == null) return;
                                final p = catalogProducts.firstWhere(
                                  (prod) => prod.id == id,
                                );
                                _addProductToQueue(p);
                              },
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    ...List.generate(_items.length, (index) {
                      final item = _items[index];
                      final isSelected = index == _previewIndex;
                      return InkWell(
                        onTap: () => setState(() => _previewIndex = index),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? PosColors.primaryLight.withValues(alpha: 0.4)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? PosColors.primary
                                  : PosColors.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.productName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        Text(
                                          'Barcode: ${item.barcodeValue} • ${formatMmk(item.retailPrice)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: PosColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'အရေအတွက် လျှော့',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      setState(() {
                                        if (item.copies > 1) {
                                          _items[index] = item.copyWith(
                                            copies: item.copies - 1,
                                          );
                                        } else if (_items.length > 1) {
                                          _items.removeAt(index);
                                        }
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                  ),
                                  Text(
                                    '${item.copies}',
                                    key: Key('label_copies_${item.sku}'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'အရေအတွက် တိုး',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () {
                                      setState(() {
                                        _items[index] = item.copyWith(
                                          copies: item.copies + 1,
                                        );
                                      });
                                    },
                                    icon: const Icon(Icons.add_circle_outline),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    key: Key('generate_barcode_${item.sku}'),
                                    onPressed: _isSavingBarcode
                                        ? null
                                        : () =>
                                              _generateAndAssignBarcode(index),
                                    icon: const Icon(
                                      Icons.auto_awesome,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'ကိုယ်ပိုင် Barcode ဖန်တီးမည်',
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => _editBarcodeCode(index),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 15,
                                    ),
                                    label: const Text('ကုဒ်ပြင်မည်'),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                                  for (final preset in [1, 5, 10, 20])
                                    ActionChip(
                                      label: Text('×$preset'),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setState(() {
                                        _items[index] = item.copyWith(
                                          copies: preset,
                                        );
                                      }),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    // Connected printer bar
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: printerState.connectedDevice != null
                            ? PosColors.primaryLight.withValues(alpha: 0.45)
                            : PosColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: printerState.connectedDevice != null
                              ? PosColors.primary.withValues(alpha: 0.35)
                              : PosColors.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            printerState.connectedDevice != null
                                ? Icons.print_outlined
                                : Icons.print_disabled_outlined,
                            size: 18,
                            color: printerState.connectedDevice != null
                                ? PosColors.primary
                                : PosColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              printerState.connectedDevice != null
                                  ? 'Printer: ${printerState.connectedDevice!.name}'
                                  : 'Printer ချိတ်ဆက်ထားခြင်း မရှိသေးပါ။',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => const PrinterSettingsDialog(),
                            ),
                            child: Text(
                              printerState.connectedDevice != null
                                  ? 'ပြောင်းမည်'
                                  : 'ချိတ်ဆက်မည်',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('ပိတ်မည်'),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    key: const Key('print_barcode_labels_button'),
                    onPressed: printerState.isPrinting || _items.isEmpty
                        ? null
                        : _printLabels,
                    icon: const Icon(Icons.print),
                    label: Text(
                      printerState.isPrinting
                          ? 'Print ထုတ်နေသည်...'
                          : 'စတစ်ကာ Print ထုတ်မည် ($totalCopies)',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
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
