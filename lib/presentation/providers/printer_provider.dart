import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/barcode_label_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shift_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/printer_repository.dart';
import '../../domain/utils/uuid_generator.dart';
import '../printing/receipt_widget_capture.dart';
import 'auth_provider.dart';
import 'di_providers.dart';
import 'receipt_profile_provider.dart';

class PrinterState {
  const PrinterState({
    this.isScanning = false,
    this.isPrinting = false,
    this.devices = const [],
    this.connectedDevice,
    this.errorMessage,
  });

  final bool isScanning;
  final bool isPrinting;
  final List<PrinterDevice> devices;
  final PrinterDevice? connectedDevice;
  final String? errorMessage;

  PrinterState copyWith({
    bool? isScanning,
    bool? isPrinting,
    List<PrinterDevice>? devices,
    Object? connectedDevice = _sentinel,
    Object? errorMessage = _sentinel,
  }) {
    return PrinterState(
      isScanning: isScanning ?? this.isScanning,
      isPrinting: isPrinting ?? this.isPrinting,
      devices: devices ?? this.devices,
      connectedDevice: identical(connectedDevice, _sentinel)
          ? this.connectedDevice
          : connectedDevice as PrinterDevice?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

const Object _sentinel = Object();

final printerNotifierProvider = NotifierProvider<PrinterNotifier, PrinterState>(
  PrinterNotifier.new,
);

/// Manages thermal printer discovery, paper size selection, widget image capture, and printing.
class PrinterNotifier extends Notifier<PrinterState> {
  @override
  PrinterState build() => const PrinterState();

  PrinterRepository get _repo => ref.read(printerRepositoryProvider);
  ReceiptWidgetCapture get _capture => ref.read(receiptWidgetCaptureProvider);

  Future<void> loadConnected() async {
    final device = await _repo.getConnectedDevice();
    state = state.copyWith(connectedDevice: device);
  }

  Future<void> scanDevices() async {
    state = state.copyWith(isScanning: true, errorMessage: null);
    try {
      final devices = await _repo.scanDevices();
      final connected = await _repo.getConnectedDevice();
      state = state.copyWith(
        isScanning: false,
        devices: devices,
        connectedDevice: connected,
      );
    } on PosException catch (e) {
      state = state.copyWith(isScanning: false, errorMessage: e.message);
    } catch (_) {
      state = state.copyWith(
        isScanning: false,
        errorMessage: 'Printer ရှာဖွေရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
      );
    }
  }

  Future<void> connect(PrinterDevice device) async {
    state = state.copyWith(errorMessage: null);
    try {
      await _repo.connect(device);
      state = state.copyWith(connectedDevice: device);
    } on PosException catch (e) {
      state = state.copyWith(errorMessage: e.message);
    }
  }

  Future<void> setPaperWidth(int paperWidthMm) async {
    await _repo.setPaperWidth(paperWidthMm);
    final updated = await _repo.getConnectedDevice();
    state = state.copyWith(connectedDevice: updated);
  }

  Future<void> disconnect() async {
    await _repo.disconnect();
    state = state.copyWith(connectedDevice: null);
  }

  Future<String?> printReceipt(SaleReceipt receipt) async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final device = state.connectedDevice ?? await _repo.getConnectedDevice();
      if (device == null) {
        throw const PosException(
          'Printer ချိတ်ဆက်ထားခြင်း မရှိသေးပါ။ Printer Settings မှ ချိတ်ဆက်ပါ။',
        );
      }
      final imagePayload = await _capture.captureReceipt(
        receipt: receipt,
        paperSize: device.paperSize,
        shopProfile: ref.read(receiptProfileProvider),
      );
      await ref
          .read(printReceiptUseCaseProvider)
          .execute(receipt, imagePayload: imagePayload);
      state = state.copyWith(isPrinting: false);
      return null;
    } on PosException catch (e) {
      state = state.copyWith(isPrinting: false, errorMessage: e.message);
      return e.message;
    } catch (_) {
      const msg = 'Print ထုတ်ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။';
      state = state.copyWith(isPrinting: false, errorMessage: msg);
      return msg;
    }
  }

  Future<String?> printShiftReport(ShiftReportSummary report) async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final device = state.connectedDevice ?? await _repo.getConnectedDevice();
      if (device == null) {
        throw const PosException(
          'Printer ချိတ်ဆက်ထားခြင်း မရှိသေးပါ။ Printer Settings မှ ချိတ်ဆက်ပါ။',
        );
      }
      final imagePayload = await _capture.captureShiftReport(
        report: report,
        paperSize: device.paperSize,
      );
      await _repo.printShiftReport(report, imagePayload: imagePayload);
      state = state.copyWith(isPrinting: false);
      return null;
    } on PosException catch (e) {
      state = state.copyWith(isPrinting: false, errorMessage: e.message);
      return e.message;
    } catch (_) {
      const msg = 'Shift Report Print ထုတ်ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။';
      state = state.copyWith(isPrinting: false, errorMessage: msg);
      return msg;
    }
  }

  Future<String?> printTestPage({
    required String shopName,
    required String counterName,
  }) async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final device = state.connectedDevice ?? await _repo.getConnectedDevice();
      if (device == null) {
        throw const PosException(
          'Printer ချိတ်ဆက်ထားခြင်း မရှိသေးပါ။ Printer Settings မှ ချိတ်ဆက်ပါ။',
        );
      }
      final imagePayload = await _capture.captureTestPage(
        shopName: shopName,
        counterName: counterName,
        paperSize: device.paperSize,
      );
      await _repo.printTestPage(
        shopName: shopName,
        counterName: counterName,
        imagePayload: imagePayload,
      );
      state = state.copyWith(isPrinting: false);
      return null;
    } on PosException catch (e) {
      state = state.copyWith(isPrinting: false, errorMessage: e.message);
      return e.message;
    } catch (_) {
      const msg = 'Test print မအောင်မြင်ပါ။';
      state = state.copyWith(isPrinting: false, errorMessage: msg);
      return msg;
    }
  }

  Future<String?> printBarcodeLabels({
    required List<BarcodeLabelItem> items,
    required BarcodeLabelPrintConfig config,
  }) async {
    state = state.copyWith(isPrinting: true, errorMessage: null);
    try {
      final device = state.connectedDevice ?? await _repo.getConnectedDevice();
      if (device == null) {
        throw const PosException(
          'Printer ချိတ်ဆက်ထားခြင်း မရှိသေးပါ။ Printer Settings မှ ချိတ်ဆက်ပါ။',
        );
      }
      final validItems = items
          .where((i) => i.copies > 0 && i.barcodeValue.trim().isNotEmpty)
          .toList();
      if (validItems.isEmpty) {
        throw const PosException(
          'Print ထုတ်မည့် Barcode စတစ်ကာ အနည်းဆုံး ၁ ခု ရွေးချယ်ပါ။',
        );
      }

      final captured = <({ReceiptImagePayload image, int copies})>[];
      for (final item in validItems) {
        final payload = await _capture.captureBarcodeLabel(
          item: item,
          config: config,
        );
        captured.add((image: payload, copies: item.copies));
      }

      await _repo.printBarcodeLabels(
        labels: captured,
        labelSize: config.labelSize,
        language: config.printerLanguage,
      );

      final session = ref.read(authNotifierProvider).session;
      if (session != null) {
        final totalStickers = validItems.fold<int>(
          0,
          (sum, i) => sum + i.copies,
        );
        await ref
            .read(auditRepositoryProvider)
            .recordAuditLog(
              AuditLogEntry(
                id: UuidGenerator.v7(),
                action: AuditActionType.barcodeLabelsPrinted,
                actorUserId: session.userId,
                actorName: session.fullName,
                actorRole: session.role,
                details:
                    'Barcode စတစ်ကာ $totalStickers ခု (${validItems.length} မျိုး • ${config.labelSize.label} • ${config.printerLanguage.apiValue}) Print ထုတ်ခဲ့သည်',
                createdAt: DateTime.now(),
              ),
            );
      }

      state = state.copyWith(isPrinting: false);
      return null;
    } on PosException catch (e) {
      state = state.copyWith(isPrinting: false, errorMessage: e.message);
      return e.message;
    } catch (_) {
      const msg = 'Barcode စတစ်ကာ Print ထုတ်ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။';
      state = state.copyWith(isPrinting: false, errorMessage: msg);
      return msg;
    }
  }
}
