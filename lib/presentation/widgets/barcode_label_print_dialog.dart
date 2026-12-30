import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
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
        _t(
          'New barcode $generated saved to ${item.productName}',
          'ဘားကုဒ်အသစ် $generated ကို ${item.productName} တွင် သိမ်းပြီးပါပြီ',
        ),
      );
    } on PosException catch (e) {
      if (!mounted) return;
      _showToast(e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showToast(
        _t(
          'Could not save barcode. Please try again.',
          'ဘားကုဒ် သိမ်း၍မရပါ။ ထပ်ကြိုးစားပါ။',
        ),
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
        title: Text(_t('Edit barcode', 'ဘားကုဒ် ပြင်ရန်')),
        content: TextField(
          key: const Key('edit_label_barcode_field'),
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: _t('Barcode or SKU', 'ဘားကုဒ် / SKU'),
            hintText: '2000001000017',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(_t('Cancel', 'မလုပ်တော့ပါ')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(_t('Apply', 'အသုံးပြုမည်')),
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
    _showToast(
      _t('Sent $total labels to printer', 'စတစ်ကာ $total ခု ထုတ်ရန် ပို့ပြီးပါပြီ'),
    );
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

  /// Picks a single-language string based on the current app language.
  String _t(String en, String my) => _english ? en : my;

  bool get _english => ref.read(appLanguageProvider) == AppLanguage.en;

  String _priceModeLabel(BarcodeLabelPriceMode m) => switch (m) {
    BarcodeLabelPriceMode.retail => _t('Retail', 'လက်လီဈေး'),
    BarcodeLabelPriceMode.wholesale => _t('Wholesale', 'လက်ကားဈေး'),
    BarcodeLabelPriceMode.none => _t('No price', 'ဈေးမပြ'),
  };

  String _printerLanguageLabel(LabelPrinterLanguage l) => switch (l) {
    LabelPrinterLanguage.tspl => _t('Label printer (TSPL)', 'Label စက် (TSPL)'),
    LabelPrinterLanguage.escPosRaster => _t(
      'Receipt printer (ESC/POS)',
      'ပြေစာစက် (ESC/POS)',
    ),
  };

  Widget _settingDropdown<T>({
    required Key key,
    required String label,
    required T value,
    required List<T> values,
    required String Function(T) labelOf,
    required ValueChanged<T> onChanged,
  }) {
    return DropdownButtonFormField<T>(
      key: key,
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: values
          .map(
            (v) => DropdownMenuItem<T>(
              value: v,
              child: Text(labelOf(v), overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }

  Widget _buildPreview(BarcodeLabelItem? previewItem, BarcodeLabelPrintConfig config) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_t('Preview', 'နမူနာ')} • ${_labelSize.label}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              if (previewItem != null && _items.length > 1)
                Text(
                  '${_previewIndex + 1} / ${_items.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (previewItem == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                _t('Select a product', 'ပစ္စည်းတစ်ခု ရွေးပါ'),
                style: const TextStyle(color: PosColors.textSecondary),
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
                    color: PosColors.textSecondary.withValues(alpha: 0.35),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: 240,
                  height: 240 * (_labelSize.heightPx / _labelSize.widthPx),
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
    );
  }

  Widget _buildSettings() {
    final sizeField = _settingDropdown<LabelSize>(
      key: const Key('label_size_dropdown'),
      label: _t('Label size', 'အရွယ်အစား'),
      value: _labelSize,
      values: LabelSize.values,
      labelOf: (s) => s.label,
      onChanged: (v) => setState(() => _labelSize = v),
    );
    final symbologyField = _settingDropdown<BarcodeSymbology>(
      key: const Key('label_symbology_dropdown'),
      label: _t('Barcode type', 'ဘားကုဒ်အမျိုးအစား'),
      value: _symbology,
      values: BarcodeSymbology.values,
      labelOf: (s) => s.label,
      onChanged: (v) => setState(() => _symbology = v),
    );
    final printerField = _settingDropdown<LabelPrinterLanguage>(
      key: const Key('label_printer_protocol_dropdown'),
      label: _t('Printer type', 'ပရင်တာအမျိုးအစား'),
      value: _printerLanguage,
      values: LabelPrinterLanguage.values,
      labelOf: _printerLanguageLabel,
      onChanged: (v) => setState(() => _printerLanguage = v),
    );
    final priceField = _settingDropdown<BarcodeLabelPriceMode>(
      key: const Key('label_price_mode_dropdown'),
      label: _t('Price', 'ဈေးနှုန်း'),
      value: _priceMode,
      values: BarcodeLabelPriceMode.values,
      labelOf: _priceModeLabel,
      onChanged: (v) => setState(() => _priceMode = v),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: sizeField),
            const SizedBox(width: 10),
            Expanded(child: symbologyField),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: printerField),
            const SizedBox(width: 10),
            Expanded(child: priceField),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilterChip(
              label: Text(_t('Shop name', 'ဆိုင်အမည်')),
              selected: _showShopName,
              onSelected: (v) => setState(() => _showShopName = v),
            ),
            FilterChip(
              label: const Text('SKU'),
              selected: _showSku,
              onSelected: (v) => setState(() => _showSku = v),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQueueItem(int index) {
    final item = _items[index];
    final isSelected = index == _previewIndex;
    return InkWell(
      onTap: () => setState(() => _previewIndex = index),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        decoration: BoxDecoration(
          color: isSelected
              ? PosColors.primaryLight.withValues(alpha: 0.4)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? PosColors.primary : PosColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.barcodeValue} • ${formatMmk(item.retailPrice)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: PosColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _t('Less', 'လျှော့'),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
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
                        icon: const Icon(Icons.remove),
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
                        tooltip: _t('More', 'တိုး'),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () {
                          setState(() {
                            _items[index] = item.copyWith(
                              copies: item.copies + 1,
                            );
                          });
                        },
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: Key('generate_barcode_${item.sku}'),
                  onPressed: _isSavingBarcode
                      ? null
                      : () => _generateAndAssignBarcode(index),
                  icon: const Icon(Icons.auto_awesome, size: 15),
                  label: Text(_t('New code', 'ကုဒ်အသစ်')),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _editBarcodeCode(index),
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: Text(_t('Edit code', 'ကုဒ်ပြင်')),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                for (final preset in [5, 10, 20])
                  ActionChip(
                    label: Text('×$preset'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _items[index] = item.copyWith(copies: preset);
                    }),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when the app language changes.
    ref.watch(appLanguageProvider);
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
    final connected = printerState.connectedDevice != null;

    final queueHeader = Row(
      children: [
        Expanded(
          child: Text(
            '${_t('Products', 'ပစ္စည်းများ')} (${_items.length})',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        if (catalogProducts.isNotEmpty)
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<String>(
              key: const Key('label_add_product_dropdown'),
              initialValue: null,
              isExpanded: true,
              hint: Text(
                _t('+ Add product', '+ ပစ္စည်းထည့်'),
                overflow: TextOverflow.ellipsis,
              ),
              isDense: true,
              items: catalogProducts
                  .map(
                    (p) => DropdownMenuItem(
                      value: p.id,
                      child: Text(p.name, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (id) {
                if (id == null) return;
                final p = catalogProducts.firstWhere((prod) => prod.id == id);
                _addProductToQueue(p);
              },
            ),
          ),
      ],
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 740),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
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
                  Expanded(
                    child: Text(
                      _t('Print Barcode Labels', 'ဘားကုဒ် စတစ်ကာ ထုတ်ရန်'),
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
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
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 640;
                    final top = wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 290,
                                child: _buildPreview(previewItem, config),
                              ),
                              const SizedBox(width: 16),
                              Expanded(child: _buildSettings()),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildPreview(previewItem, config),
                              const SizedBox(height: 14),
                              _buildSettings(),
                            ],
                          );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        top,
                        const SizedBox(height: 16),
                        queueHeader,
                        const SizedBox(height: 8),
                        ...List.generate(_items.length, _buildQueueItem),
                      ],
                    );
                  },
                ),
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(
                children: [
                  Icon(
                    connected
                        ? Icons.print_outlined
                        : Icons.print_disabled_outlined,
                    size: 18,
                    color: connected ? PosColors.primary : PosColors.warning,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      connected
                          ? printerState.connectedDevice!.name
                          : _t('No printer', 'ပရင်တာ မချိတ်ရသေး'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('label_printer_settings_button'),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const PrinterSettingsDialog(),
                    ),
                    child: Text(
                      connected
                          ? _t('Change', 'ပြောင်းမည်')
                          : _t('Connect', 'ချိတ်ဆက်မည်'),
                    ),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    key: const Key('print_barcode_labels_button'),
                    onPressed: printerState.isPrinting || _items.isEmpty
                        ? null
                        : _printLabels,
                    icon: const Icon(Icons.print),
                    label: Text(
                      printerState.isPrinting
                          ? _t('Printing...', 'ထုတ်နေသည်...')
                          : '${_t('Print', 'ထုတ်မည်')} ($totalCopies)',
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
