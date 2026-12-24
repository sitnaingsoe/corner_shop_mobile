import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';
import '../providers/auth_provider.dart';
import '../providers/mmqr_profile_provider.dart';
import '../providers/printer_provider.dart';
import '../theme/pos_theme.dart';
import 'mmqr_payment_dialogs.dart';

class PrinterSettingsDialog extends ConsumerStatefulWidget {
  const PrinterSettingsDialog({super.key});

  @override
  ConsumerState<PrinterSettingsDialog> createState() =>
      _PrinterSettingsDialogState();
}

class _PrinterSettingsDialogState extends ConsumerState<PrinterSettingsDialog> {
  late TaxMode _taxMode;
  late TextEditingController _taxRateController;

  @override
  void initState() {
    super.initState();
    final authState = ref.read(authNotifierProvider);
    _taxMode = authState.taxMode;
    _taxRateController = TextEditingController(
      text: authState.taxRatePercent > 0
          ? authState.taxRatePercent.toStringAsFixed(0)
          : '',
    );
    Future.microtask(() {
      ref.read(printerNotifierProvider.notifier).scanDevices();
    });
  }

  @override
  void dispose() {
    _taxRateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final printerState = ref.watch(printerNotifierProvider);
    final printerNotifier = ref.read(printerNotifierProvider.notifier);
    final session = ref.watch(authNotifierProvider.select((s) => s.session));

    return Dialog(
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
                      'Printer နှင့် အခွန် ချိန်ညှိချက်',
                      style: TextStyle(
                        fontSize: 18,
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
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Bluetooth / USB Printer များ',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: printerState.isScanning
                        ? null
                        : printerNotifier.scanDevices,
                    icon: const Icon(Icons.refresh, size: 17),
                    label: const Text('ရှာမည်'),
                  ),
                ],
              ),
              if (printerState.errorMessage != null) ...[
                Text(
                  printerState.errorMessage!,
                  style: const TextStyle(color: PosColors.danger, fontSize: 12),
                ),
                const SizedBox(height: 8),
              ],
              if (printerState.isScanning)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                ...printerState.devices.map((device) {
                  final isConnected =
                      printerState.connectedDevice?.id == device.id;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isConnected
                          ? PosColors.primaryLight.withValues(alpha: 0.45)
                          : PosColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isConnected
                            ? PosColors.primary
                            : PosColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          device.connectionType == PrinterConnectionType.usb
                              ? Icons.usb
                              : Icons.bluetooth,
                          color: PosColors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                device.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                '${device.connectionType.label} • ${device.paperWidthMm}mm (${device.address})',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: PosColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isConnected)
                          TextButton(
                            onPressed: printerNotifier.disconnect,
                            child: const Text('ဖြုတ်မည်'),
                          )
                        else
                          FilledButton.tonal(
                            key: Key('connect_printer_${device.id}'),
                            onPressed: () => printerNotifier.connect(device),
                            child: const Text('ချိတ်မည်'),
                          ),
                      ],
                    ),
                  );
                }),
              if (printerState.connectedDevice != null) ...[
                const SizedBox(height: 8),
                const Text(
                  'စက္ကူအရွယ်အစား (Thermal Paper Size)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  key: const Key('printer_paper_size_selector'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 58, label: Text('58mm (384px)')),
                    ButtonSegment(value: 80, label: Text('80mm (576px)')),
                  ],
                  selected: {printerState.connectedDevice!.paperSize.widthMm},
                  onSelectionChanged: (selected) {
                    printerNotifier.setPaperWidth(selected.first);
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const Key('test_print_button'),
                  onPressed: printerState.isPrinting
                      ? null
                      : () async {
                          final err = await printerNotifier.printTestPage(
                            shopName: session?.shop.name ?? 'Corner Shop POS',
                            counterName: session?.counter.name ?? 'ပင်မကောင်တာ',
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                err ?? 'Test Print အောင်မြင်စွာ ထုတ်ပြီးပါပြီ',
                              ),
                              backgroundColor: err != null
                                  ? PosColors.danger
                                  : PosColors.primary,
                            ),
                          );
                        },
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text('Test Print ထုတ်စမ်းမည်'),
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, color: PosColors.border),
              ),
              const Text(
                'အခွန် (Tax) တွက်ချက်မှု',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<TaxMode>(
                initialValue: _taxMode,
                decoration: const InputDecoration(labelText: 'အခွန်ပုံစံ'),
                items: TaxMode.values
                    .map(
                      (m) => DropdownMenuItem(value: m, child: Text(m.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _taxMode = v);
                },
              ),
              if (_taxMode != TaxMode.none) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _taxRateController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'အခွန်နှုန်း (%)',
                    hintText: 'ဥပမာ - 5',
                  ),
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, color: PosColors.border),
              ),
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MMQR / KBZPay QR',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'ငွေရှင်းချိန် အင်တာနက်မလိုဘဲ Dynamic QR ထုတ်ရန်',
                          style: TextStyle(
                            fontSize: 12,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: const Key('open_mmqr_settings_button'),
                    onPressed: () => showMmqrSettingsDialog(context),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                    label: Text(
                      ref.watch(mmqrProfileProvider).isConfigured
                          ? 'ပြင်ဆင်မည်'
                          : 'သတ်မှတ်မည်',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  final rate =
                      double.tryParse(_taxRateController.text.trim()) ?? 0;
                  await ref
                      .read(authNotifierProvider.notifier)
                      .configureTax(
                        taxMode: _taxMode,
                        taxRatePercent: _taxMode == TaxMode.none ? 0 : rate,
                      );
                  if (context.mounted) Navigator.of(context).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                child: const Text('သိမ်းဆည်းမည်'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
