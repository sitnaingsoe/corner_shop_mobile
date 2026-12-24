import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../domain/entities/shop_entities.dart';
import '../../domain/utils/emvco_mmqr_builder.dart';
import '../l10n/ui.dart';
import '../providers/di_providers.dart';
import '../providers/mmqr_profile_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

/// Opens the shop's static MMQR / KBZPay QR setup dialog.
/// Returns `true` when a valid QR payload was saved.
Future<bool> showMmqrSettingsDialog(BuildContext context) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => const MmqrSettingsDialog(),
  );
  return saved ?? false;
}

/// Shows an offline dynamic MMQR / KBZPay QR code with [amountMmk] embedded.
///
/// Returns the confirmed payment reference string when the cashier taps
/// "Payment Received", or `null` when cancelled.
Future<String?> showDynamicMmqrDialog(
  BuildContext context, {
  required MmqrProfile profile,
  required int amountMmk,
  String? initialReference,
}) async {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DynamicMmqrDialog(
      profile: profile,
      amountMmk: amountMmk,
      initialReference: initialReference,
    ),
  );
}

class MmqrSettingsDialog extends ConsumerStatefulWidget {
  const MmqrSettingsDialog({super.key});

  @override
  ConsumerState<MmqrSettingsDialog> createState() => _MmqrSettingsDialogState();
}

class _MmqrSettingsDialogState extends ConsumerState<MmqrSettingsDialog> {
  late final TextEditingController _payloadController;
  late final TextEditingController _nameController;
  bool _showCamera = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = ref.read(mmqrProfileProvider);
    _payloadController = TextEditingController(text: current.basePayload);
    _nameController = TextEditingController(text: current.merchantName);
  }

  @override
  void dispose() {
    _payloadController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  bool get _isPayloadValid {
    final text = _payloadController.text.trim();
    return text.isNotEmpty && EmvcoMmqrBuilder.isValidPayload(text);
  }

  String? get _detectedMerchantName {
    final text = _payloadController.text.trim();
    if (!EmvcoMmqrBuilder.isValidPayload(text)) return null;
    return EmvcoMmqrBuilder.extractMerchantName(text);
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        if (!EmvcoMmqrBuilder.isValidPayload(raw)) {
          setState(() {
            _showCamera = false;
            _error =
                'ဖတ်မိသော QR သည် MMQR / EMVCo format မမှန်ကန်ပါ။';
          });
          return;
        }
        final detected = EmvcoMmqrBuilder.extractMerchantName(raw);
        setState(() {
          _payloadController.text = raw;
          if (_nameController.text.trim().isEmpty && detected != null) {
            _nameController.text = detected;
          }
          _showCamera = false;
          _error = null;
        });
        return;
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await ref
        .read(mmqrProfileProvider.notifier)
        .savePayload(
          _payloadController.text,
          customName: _nameController.text,
        );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _clear() async {
    await ref.read(mmqrProfileProvider.notifier).clear();
    if (!mounted) return;
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final cameraSupported = ref.watch(cameraScannerAvailableProvider);
    final current = ref.watch(mmqrProfileProvider);
    final detectedName = _detectedMerchantName;
    final payloadText = _payloadController.text.trim();
    final showPreview = payloadText.isNotEmpty && _isPayloadValid;

    return Dialog(
      key: const Key('mmqr_settings_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'MMQR / KBZPay QR သတ်မှတ်ချက်',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Text(
                'ဆိုင်၏ Static MMQR / KBZPay QR ကို တစ်ကြိမ်သိမ်းထားပါက ငွေရှင်းချိန်တွင် အင်တာနက်မလိုဘဲ ကျသင့်ငွေအတိအကျပါသော Dynamic QR ထုတ်ပေးနိုင်ပါသည်။',
                style: TextStyle(
                  fontSize: 12.5,
                  color: PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              if (cameraSupported) ...[
                OutlinedButton.icon(
                  key: const Key('mmqr_scan_static_button'),
                  onPressed: () => setState(() {
                    _showCamera = !_showCamera;
                    _error = null;
                  }),
                  icon: Icon(
                    _showCamera
                        ? Icons.close_rounded
                        : Icons.qr_code_scanner_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _showCamera
                        ? 'ကင်မရာပိတ်မည်'
                        : 'ဆိုင် QR ကို ကင်မရာဖြင့် ဖတ်မည်',
                  ),
                ),
                if (_showCamera) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: 220,
                      child: MobileScanner(onDetect: _onBarcodeDetected),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
              TextField(
                key: const Key('mmqr_payload_field'),
                controller: _payloadController,
                minLines: 2,
                maxLines: 4,
                onChanged: (_) => setState(() => _error = null),
                decoration: const InputDecoration(
                  labelText: 'Static MMQR / EMVCo QR String',
                  hintText: '000201010211...',
                  prefixIcon: Icon(Icons.qr_code_2_rounded),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('mmqr_merchant_name_field'),
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'ဆိုင် / Merchant အမည် (ပြသရန်)',
                  hintText: detectedName ?? 'ဥပမာ - Corner Shop',
                  prefixIcon: const Icon(Icons.storefront_outlined),
                ),
              ),
              if (showPreview) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: PosColors.success.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      QrImageView(
                        data: payloadText,
                        size: 72,
                        backgroundColor: Colors.white,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'QR ပုံစံ မှန်ကန်ပါသည် (CRC-16 OK)',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: PosColors.success,
                              ),
                            ),
                            if (detectedName != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Merchant: $detectedName',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: PosColors.textPrimary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (current.isConfigured)
                    TextButton(
                      onPressed: _saving ? null : _clear,
                      child: const Text(
                        'ဖျက်မည်',
                        style: TextStyle(color: PosColors.danger),
                      ),
                    ),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('မလုပ်တော့ပါ'),
                  ),
                  FilledButton(
                    key: const Key('mmqr_save_button'),
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: PosColors.primary,
                    ),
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

class DynamicMmqrDialog extends ConsumerStatefulWidget {
  const DynamicMmqrDialog({
    super.key,
    required this.profile,
    required this.amountMmk,
    this.initialReference,
  });

  final MmqrProfile profile;
  final int amountMmk;
  final String? initialReference;

  @override
  ConsumerState<DynamicMmqrDialog> createState() => _DynamicMmqrDialogState();
}

class _DynamicMmqrDialogState extends ConsumerState<DynamicMmqrDialog> {
  late final TextEditingController _referenceController;
  String? _dynamicPayload;
  String? _buildError;

  @override
  void initState() {
    super.initState();
    _referenceController = TextEditingController(
      text: widget.initialReference?.trim().isNotEmpty == true
          ? widget.initialReference!.trim()
          : 'MMQR',
    );
    _rebuildPayload();
  }

  @override
  void dispose() {
    _referenceController.dispose();
    super.dispose();
  }

  void _rebuildPayload() {
    try {
      _dynamicPayload = EmvcoMmqrBuilder.buildDynamicPayload(
        basePayload: widget.profile.basePayload,
        amountMmk: widget.amountMmk,
        reference: _referenceController.text,
      );
      _buildError = null;
    } on FormatException catch (e) {
      _dynamicPayload = null;
      _buildError = e.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    final merchantTitle = widget.profile.merchantName.trim().isNotEmpty
        ? widget.profile.merchantName.trim()
        : (EmvcoMmqrBuilder.extractMerchantName(widget.profile.basePayload) ??
              'MMQR / KBZPay');

    return Dialog(
      key: const Key('dynamic_mmqr_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
                      'MMQR / KBZPay ဖြင့် ပေးချေရန်',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('mmqr_edit_from_checkout_button'),
                    tooltip: 'QR ပြင်ဆင်ရန်',
                    onPressed: () async {
                      final updated = await showMmqrSettingsDialog(context);
                      if (!updated || !context.mounted) return;
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.settings_outlined, size: 20),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PosColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      merchantTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PosColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatMmk(widget.amountMmk),
                      key: const Key('dynamic_mmqr_amount'),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: PosColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_dynamicPayload != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: PosColors.border),
                    ),
                    child: QrImageView(
                      key: const Key('dynamic_mmqr_qr_image'),
                      data: _dynamicPayload!,
                      size: 210,
                      backgroundColor: Colors.white,
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: PosColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _buildError ?? 'QR ထုတ်၍ မရပါ။',
                    style: const TextStyle(
                      fontSize: 13,
                      color: PosColors.danger,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('dynamic_mmqr_reference_field'),
                controller: _referenceController,
                onChanged: (_) => setState(_rebuildPayload),
                decoration: const InputDecoration(
                  labelText: 'ပြေစာ / လွှဲပြောင်းအမှတ် (Ref)',
                  hintText: 'ဥပမာ - INV-001 / 849201',
                  prefixIcon: Icon(Icons.tag),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PosColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: PosColors.warning,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'ဖောက်သည် ငွေလွှဲပြီးကြောင်း SMS / Notification တွင် စစ်ဆေးပြီးမှ "ငွေရရှိပြီး" ကို နှိပ်ပါ။',
                        style: TextStyle(
                          fontSize: 12,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: const Text('မလုပ်တော့ပါ'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      key: const Key('confirm_mmqr_payment_button'),
                      onPressed: _dynamicPayload == null
                          ? null
                          : () {
                              final refText = _referenceController.text.trim();
                              Navigator.of(context).pop(
                                refText.isEmpty ? 'MMQR' : refText,
                              );
                            },
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      label: const Text('ငွေရရှိပြီး'),
                    ),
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
