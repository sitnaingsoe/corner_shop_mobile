import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../domain/entities/product_entities.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../providers/cart_provider.dart';
import '../providers/di_providers.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

class BarcodeScanSessionOutcome {
  const BarcodeScanSessionOutcome({
    required this.addedCount,
    this.lastProductName,
    this.lastScannedCode,
    this.wasContinuous = false,
  });

  final int addedCount;
  final String? lastProductName;
  final String? lastScannedCode;
  final bool wasContinuous;
}

class BarcodeScanDialog extends ConsumerStatefulWidget {
  const BarcodeScanDialog({super.key, required this.sampleProducts});

  final List<Product> sampleProducts;

  @override
  ConsumerState<BarcodeScanDialog> createState() => _BarcodeScanDialogState();
}

class _BarcodeScanDialogState extends ConsumerState<BarcodeScanDialog> {
  final _codeController = TextEditingController();
  final _codeFocusNode = FocusNode();

  MobileScannerController? _scannerController;
  late bool _showCamera;
  late bool _continuousMode;
  bool _soundEnabled = true;

  int _sessionAddedCount = 0;
  int _scanPulseToken = 0;
  Product? _lastScannedProduct;
  String? _lastScannedCode;
  String? _errorMessage;

  String? _lastCameraCode;
  DateTime? _lastCameraDetectedAt;
  bool _closingAfterSingleScan = false;

  @override
  void initState() {
    super.initState();
    final cameraSupported = ref.read(cameraScannerAvailableProvider);
    // Open the camera directly on mobile devices and enable Continuous Scan by default.
    _showCamera = cameraSupported;
    _continuousMode = cameraSupported;
    if (_showCamera) {
      _ensureScannerController();
    }
  }

  void _ensureScannerController() {
    if (ref.read(cameraPreviewBuilderProvider) != null) return;
    _scannerController ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
    );
  }

  void _disposeScannerController() {
    _scannerController?.dispose();
    _scannerController = null;
  }

  void _toggleCameraView() {
    setState(() {
      _showCamera = !_showCamera;
      _errorMessage = null;
      if (_showCamera) {
        _ensureScannerController();
      } else {
        _disposeScannerController();
      }
    });
  }

  @override
  void dispose() {
    _disposeScannerController();
    _codeController.dispose();
    _codeFocusNode.dispose();
    super.dispose();
  }

  void _onMobileScannerDetect(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _handleCameraCodeDetected(raw);
        return;
      }
    }
  }

  void _handleCameraCodeDetected(String rawCode) {
    if (_closingAfterSingleScan) return;
    final code = rawCode.trim();
    if (code.isEmpty) return;

    final now = ref.read(scannerClockProvider)();
    final lastAt = _lastCameraDetectedAt;
    if (lastAt != null) {
      final elapsed = now.difference(lastAt);
      final cooldown = code == _lastCameraCode
          ? ref.read(scannerSameCodeCooldownProvider)
          : ref.read(scannerDifferentCodeCooldownProvider);
      if (elapsed < cooldown) {
        return;
      }
    }

    _lastCameraCode = code;
    _lastCameraDetectedAt = now;
    _processCode(code, fromCamera: true);
  }

  void _processCode(String rawCode, {required bool fromCamera}) {
    final code = rawCode.trim();
    if (code.isEmpty) return;

    final cartNotifier = ref.read(cartNotifierProvider.notifier);
    final feedback = ref.read(scanFeedbackProvider);
    final result = cartNotifier.scanBarcodeOrSkuDetailed(code);

    if (!result.isSuccess) {
      feedback.playError(soundEnabled: _soundEnabled);
      setState(() {
        _errorMessage = result.errorMessage;
      });
      return;
    }

    final product = result.product!;
    feedback.playSuccess(soundEnabled: _soundEnabled);

    if (!_continuousMode) {
      _closingAfterSingleScan = true;
      Navigator.of(context).pop(
        BarcodeScanSessionOutcome(
          addedCount: _sessionAddedCount + 1,
          lastProductName: product.name,
          lastScannedCode: code,
          wasContinuous: false,
        ),
      );
      return;
    }

    setState(() {
      _sessionAddedCount += 1;
      _scanPulseToken += 1;
      _lastScannedProduct = product;
      _lastScannedCode = code;
      _errorMessage = null;
      if (!fromCamera) {
        _codeController.clear();
      }
    });
    if (!fromCamera) {
      _codeFocusNode.requestFocus();
    }
  }

  void _incrementLastProduct(Product product) {
    final cartNotifier = ref.read(cartNotifierProvider.notifier);
    final feedback = ref.read(scanFeedbackProvider);
    final error = cartNotifier.addProductToCart(product);
    if (error != null) {
      feedback.playError(soundEnabled: _soundEnabled);
      setState(() => _errorMessage = error);
      return;
    }
    feedback.playSuccess(soundEnabled: _soundEnabled);
    setState(() {
      _sessionAddedCount += 1;
      _scanPulseToken += 1;
      _errorMessage = null;
    });
  }

  void _decrementLastProduct(Product product) {
    final cartNotifier = ref.read(cartNotifierProvider.notifier);
    final error = cartNotifier.decrementOrRemoveProduct(product);
    if (error != null) {
      setState(() => _errorMessage = error);
      return;
    }
    setState(() {
      if (_sessionAddedCount > 0) {
        _sessionAddedCount -= 1;
      }
      _errorMessage = null;
      if (cartNotifier.baseQtyInCart(product.id) <= 0) {
        _lastScannedProduct = null;
      }
    });
  }

  void _closeDialog() {
    Navigator.of(context).pop(
      BarcodeScanSessionOutcome(
        addedCount: _sessionAddedCount,
        lastProductName: _lastScannedProduct?.name,
        lastScannedCode: _lastScannedCode,
        wasContinuous: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCameraSupported = ref.watch(cameraScannerAvailableProvider);
    final customPreviewBuilder = ref.watch(cameraPreviewBuilderProvider);
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;
    final priceTier = ref.watch(
      cartNotifierProvider.select((s) => s.priceTier),
    );
    final totals = ref.watch(cartTotalsProvider);
    final lastProduct = _lastScannedProduct;
    final lastProductQty = lastProduct == null
        ? 0.0
        : ref.watch(
            cartNotifierProvider.select(
              (s) => s.cart
                  .where((line) => line.product.id == lastProduct.id)
                  .fold<double>(0, (sum, line) => sum + line.baseQty),
            ),
          );

    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Dialog(
      key: const Key('barcode_scanner_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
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
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  if (isCameraSupported)
                    TextButton.icon(
                      key: const Key('scanner_toggle_input_mode_button'),
                      onPressed: _toggleCameraView,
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
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  FilterChip(
                    key: const Key('scanner_continuous_mode_chip'),
                    selected: _continuousMode,
                    onSelected: (selected) {
                      setState(() => _continuousMode = selected);
                    },
                    avatar: Icon(
                      _continuousMode
                          ? Icons.repeat_on_rounded
                          : Icons.looks_one_outlined,
                      size: 16,
                      color: _continuousMode
                          ? PosColors.primaryDark
                          : PosColors.textSecondary,
                    ),
                    label: Text(
                      _continuousMode ? 'ဆက်တိုက်ဖတ်မည်' : 'တစ်ခုချင်းဖတ်မည်',
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: const Key('scanner_sound_toggle_button'),
                        tooltip: _soundEnabled
                            ? 'အသံဖွင့်ထားသည်'
                            : 'အသံပိတ်ထားသည်',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() => _soundEnabled = !_soundEnabled);
                        },
                        icon: Icon(
                          _soundEnabled
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                          size: 20,
                          color: _soundEnabled
                              ? PosColors.primary
                              : PosColors.textMuted,
                        ),
                      ),
                      if (_showCamera &&
                          isCameraSupported &&
                          _scannerController != null)
                        ValueListenableBuilder<MobileScannerState>(
                          valueListenable: _scannerController!,
                          builder: (context, scannerState, _) {
                            final unavailable =
                                scannerState.torchState ==
                                TorchState.unavailable;
                            if (unavailable) return const SizedBox.shrink();
                            final torchOn =
                                scannerState.torchState == TorchState.on;
                            return IconButton(
                              key: const Key('scanner_torch_toggle_button'),
                              tooltip: torchOn
                                  ? 'မီးပိတ်မည်'
                                  : 'မီးဖွင့်မည်',
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  _scannerController?.toggleTorch(),
                              icon: Icon(
                                torchOn
                                    ? Icons.flash_on_rounded
                                    : Icons.flash_off_rounded,
                                size: 20,
                                color: torchOn
                                    ? PosColors.warning
                                    : PosColors.textSecondary,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_showCamera && isCameraSupported) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    key: const Key('scanner_camera_preview'),
                    height: isLandscape ? 148 : 228,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (customPreviewBuilder != null)
                          customPreviewBuilder(
                            context,
                            _handleCameraCodeDetected,
                          )
                        else
                          MobileScanner(
                            controller: _scannerController,
                            onDetect: _onMobileScannerDetect,
                          ),
                        IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 210,
                              height: isLandscape ? 92 : 120,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.82),
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_sessionAddedCount > 0)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: PosColors.primaryDark.withValues(
                                  alpha: 0.9,
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.shopping_bag_outlined,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    isEnglish
                                        ? 'Scanned $_sessionAddedCount'
                                        : 'ဖတ်ပြီး $_sessionAddedCount ခု',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _continuousMode
                      ? 'ဘားကုဒ်များကို ဆက်တိုက်ချိန်ရွယ်ဖတ်နိုင်ပါသည်။'
                      : 'ဘားကုဒ်ကို ကင်မရာဘောင်အတွင်း ချိန်ရွယ်ပါ။',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosColors.textSecondary,
                  ),
                ),
              ] else ...[
                TextField(
                  key: const Key('barcode_input_field'),
                  controller: _codeController,
                  focusNode: _codeFocusNode,
                  autofocus: true,
                  onSubmitted: (value) =>
                      _processCode(value, fromCamera: false),
                  decoration: const InputDecoration(
                    labelText: 'ဘားကုဒ် သို့မဟုတ် SKU',
                    hintText: 'ဥပမာ - 1001 သို့မဟုတ် BEV-001',
                    prefixIcon: Icon(Icons.qr_code_scanner),
                  ),
                ),
                if (widget.sampleProducts.isNotEmpty) ...[
                  const SizedBox(height: 12),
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
                            onPressed: () => _processCode(
                              p.barcodes.first,
                              fromCamera: false,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('scanner_error_banner'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: PosColors.danger.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: PosColors.danger,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.danger,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 26,
                          height: 26,
                        ),
                        onPressed: () => setState(() => _errorMessage = null),
                        icon: const Icon(
                          Icons.close,
                          size: 16,
                          color: PosColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (lastProduct != null && lastProductQty > 0) ...[
                const SizedBox(height: 10),
                TweenAnimationBuilder<double>(
                  key: ValueKey<int>(_scanPulseToken),
                  tween: Tween<double>(begin: 0.96, end: 1.0),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) {
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: Container(
                    key: const Key('scanner_last_scanned_card'),
                    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                    decoration: BoxDecoration(
                      color: PosColors.primaryLight.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: PosColors.primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: PosColors.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Center(
                            child: Text(
                              '+1',
                              key: Key('scanner_increment_pulse_badge'),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                lastProduct.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatMmk(
                                  lastProduct.defaultUnit.priceFor(priceTier),
                                ),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                key: const Key('scanner_decrement_qty_button'),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(
                                  width: 32,
                                  height: 32,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: () =>
                                    _decrementLastProduct(lastProduct),
                                icon: const Icon(Icons.remove, size: 16),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  '${formatQty(lastProductQty)} ${lastProduct.baseUnitName}',
                                  key: const Key('scanner_last_product_qty'),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                              IconButton(
                                key: const Key('scanner_increment_qty_button'),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(
                                  width: 32,
                                  height: 32,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: () =>
                                    _incrementLastProduct(lastProduct),
                                icon: const Icon(
                                  Icons.add,
                                  size: 16,
                                  color: PosColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_sessionAddedCount > 0) ...[
                const SizedBox(height: 10),
                Container(
                  key: const Key('scanner_session_summary'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isEnglish
                              ? 'Cart (${totals.totalUnitCount} items)'
                              : 'ခြင်းတောင်း (${totals.totalUnitCount} ခု)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatMmk(totals.grandTotal),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: PosColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!_showCamera) ...[
                    TextButton(
                      onPressed: _closeDialog,
                      child: Text(
                        _sessionAddedCount > 0 ? 'ပိတ်မည်' : 'မလုပ်တော့ပါ',
                      ),
                    ),
                    FilledButton(
                      key: const Key('barcode_submit_button'),
                      onPressed: () =>
                          _processCode(_codeController.text, fromCamera: false),
                      child: const Text('ထည့်မည်'),
                    ),
                    if (_continuousMode && _sessionAddedCount > 0)
                      FilledButton.tonalIcon(
                        key: const Key('barcode_done_button'),
                        onPressed: _closeDialog,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          isEnglish
                              ? 'Done ($_sessionAddedCount)'
                              : 'ပြီးပါပြီ ($_sessionAddedCount)',
                        ),
                      ),
                  ] else ...[
                    if (_sessionAddedCount == 0)
                      TextButton(
                        key: const Key('barcode_done_button'),
                        onPressed: _closeDialog,
                        child: const Text('မလုပ်တော့ပါ'),
                      )
                    else
                      FilledButton.icon(
                        key: const Key('barcode_done_button'),
                        onPressed: _closeDialog,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          isEnglish
                              ? 'Done ($_sessionAddedCount)'
                              : 'ပြီးပါပြီ ($_sessionAddedCount)',
                        ),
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
