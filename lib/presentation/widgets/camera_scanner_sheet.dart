import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../domain/entities/product_entities.dart';
import '../theme/pos_theme.dart';

class BarcodeScanDialog extends StatefulWidget {
  const BarcodeScanDialog({super.key, required this.sampleProducts});

  final List<Product> sampleProducts;

  @override
  State<BarcodeScanDialog> createState() => _BarcodeScanDialogState();
}

class _BarcodeScanDialogState extends State<BarcodeScanDialog> {
  final _codeController = TextEditingController();
  bool _showCamera = false;
  bool _handledDetection = false;

  bool get _isCameraSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    if (_handledDetection) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _handledDetection = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'ဘားကုဒ် / SKU စကင်န်ဖတ်ရန်',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  if (_isCameraSupported)
                    TextButton.icon(
                      onPressed: () {
                        setState(() => _showCamera = !_showCamera);
                      },
                      icon: Icon(
                        _showCamera
                            ? Icons.keyboard_outlined
                            : Icons.camera_alt_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _showCamera ? 'စာရိုက်မည်' : 'ကင်မရာဖွင့်မည်',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_showCamera && _isCameraSupported) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    // Keep the preview short in landscape so the buttons stay
                    // reachable on small screens.
                    height:
                        MediaQuery.orientationOf(context) ==
                            Orientation.landscape
                        ? 150
                        : 240,
                    child: MobileScanner(onDetect: _onBarcodeDetected),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'ဘားကုဒ်ကို ကင်မရာဘောင်အတွင်း ချိန်ရွယ်ပါ။',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: PosColors.textSecondary,
                  ),
                ),
              ] else ...[
                TextField(
                  key: const Key('barcode_input_field'),
                  controller: _codeController,
                  autofocus: true,
                  onSubmitted: (value) => Navigator.of(context).pop(value),
                  decoration: const InputDecoration(
                    labelText: 'ဘားကုဒ် သို့မဟုတ် SKU',
                    hintText: 'ဥပမာ - 1001 သို့မဟုတ် BEV-001',
                    prefixIcon: Icon(Icons.qr_code_scanner),
                  ),
                ),
                if (widget.sampleProducts.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'အမြန်စမ်းသပ် ဘားကုဒ်များ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: PosColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: widget.sampleProducts
                        .where((p) => p.barcodes.isNotEmpty)
                        .map(
                          (p) => ActionChip(
                            label: Text('${p.barcodes.first} • ${p.name}'),
                            onPressed: () =>
                                Navigator.of(context).pop(p.barcodes.first),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  if (!_showCamera) ...[
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('barcode_submit_button'),
                      onPressed: () =>
                          Navigator.of(context).pop(_codeController.text),
                      child: const Text('ထည့်မည်'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
