// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shift_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/printer_repository.dart';
import '../hardware/esc_pos_receipt_builder.dart';
import '../hardware/printer_driver.dart';
import '../hardware/tspl_label_builder.dart';
import '../local/session_preferences.dart';

class PrinterRepositoryImpl implements PrinterRepository {
  PrinterRepositoryImpl({
    required SessionPreferences preferences,
    required HardwarePrinterDriver bluetoothDriver,
    required HardwarePrinterDriver usbDriver,
    EscPosReceiptBuilder receiptBuilder = const EscPosReceiptBuilder(),
    TsplLabelBuilder tsplBuilder = const TsplLabelBuilder(),
  }) : _preferences = preferences,
       _bluetoothDriver = bluetoothDriver,
       _usbDriver = usbDriver,
       _receiptBuilder = receiptBuilder,
       _tsplBuilder = tsplBuilder;

  final SessionPreferences _preferences;
  final HardwarePrinterDriver _bluetoothDriver;
  final HardwarePrinterDriver _usbDriver;
  final EscPosReceiptBuilder _receiptBuilder;
  final TsplLabelBuilder _tsplBuilder;
  PrinterDevice? _connectedDevice;

  HardwarePrinterDriver _driverFor(PrinterConnectionType type) {
    return type == PrinterConnectionType.usb ? _usbDriver : _bluetoothDriver;
  }

  @override
  Future<List<PrinterDevice>> scanDevices() async {
    final results = await Future.wait([
      _bluetoothDriver.scanDevices(),
      _usbDriver.scanDevices(),
    ]);
    return [...results[0], ...results[1]];
  }

  @override
  Future<PrinterDevice?> getConnectedDevice() async {
    if (_connectedDevice != null) return _connectedDevice;
    final saved = await _preferences.loadSavedPrinter();
    if (saved != null) {
      try {
        await _driverFor(saved.connectionType).connect(saved);
        _connectedDevice = saved;
      } catch (_) {
        _connectedDevice = null;
      }
    }
    return _connectedDevice;
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    if (_connectedDevice != null &&
        _connectedDevice!.connectionType != device.connectionType) {
      await _driverFor(_connectedDevice!.connectionType).disconnect();
    }
    await _driverFor(device.connectionType).connect(device);
    _connectedDevice = device;
    await _preferences.savePrinter(device);
  }

  @override
  Future<void> setPaperWidth(int paperWidthMm) async {
    final device = await getConnectedDevice();
    if (device == null) return;
    final normalized = ReceiptPaperSize.fromMm(paperWidthMm).widthMm;
    final updated = device.copyWith(paperWidthMm: normalized);
    _connectedDevice = updated;
    await _preferences.savePrinter(updated);
  }

  @override
  Future<void> disconnect() async {
    if (_connectedDevice != null) {
      await _driverFor(_connectedDevice!.connectionType).disconnect();
    }
    _connectedDevice = null;
    await _preferences.savePrinter(null);
  }

  @override
  Future<void> printReceipt(
    SaleReceipt receipt, {
    ReceiptImagePayload? imagePayload,
  }) async {
    final device = await getConnectedDevice();
    if (device == null) {
      throw const PosException('Printer ချိတ်ဆက်ထားခြင်း မရှိပါ။');
    }
    if (imagePayload != null) {
      final rasterBytes = _receiptBuilder.buildRasterBitmap(imagePayload);
      await _driverFor(device.connectionType)
          .writeImage(image: imagePayload, escPosBytes: rasterBytes);
      return;
    }
    final lineWidth = device.paperWidthMm >= 80 ? 48 : 32;
    final bytes = _receiptBuilder.buildReceipt(receipt, lineWidth: lineWidth);
    await _driverFor(device.connectionType).writeBytes(bytes);
  }

  @override
  Future<void> printShiftReport(
    ShiftReportSummary report, {
    ReceiptImagePayload? imagePayload,
  }) async {
    final device = await getConnectedDevice();
    if (device == null) {
      throw const PosException('Printer ချိတ်ဆက်ထားခြင်း မရှိပါ။');
    }
    if (imagePayload != null) {
      final rasterBytes = _receiptBuilder.buildRasterBitmap(imagePayload);
      await _driverFor(device.connectionType)
          .writeImage(image: imagePayload, escPosBytes: rasterBytes);
      return;
    }
    final lineWidth = device.paperWidthMm >= 80 ? 48 : 32;
    final bytes = _receiptBuilder.buildShiftReport(
      report,
      lineWidth: lineWidth,
    );
    await _driverFor(device.connectionType).writeBytes(bytes);
  }

  @override
  Future<void> printTestPage({
    required String shopName,
    required String counterName,
    ReceiptImagePayload? imagePayload,
  }) async {
    final device = await getConnectedDevice();
    if (device == null) {
      throw const PosException('Printer ချိတ်ဆက်ထားခြင်း မရှိပါ။');
    }
    if (imagePayload != null) {
      final rasterBytes = _receiptBuilder.buildRasterBitmap(imagePayload);
      await _driverFor(device.connectionType)
          .writeImage(image: imagePayload, escPosBytes: rasterBytes);
      return;
    }
    final lineWidth = device.paperWidthMm >= 80 ? 48 : 32;
    final bytes = _receiptBuilder.buildTestPage(
      shopName: shopName,
      counterName: counterName,
      lineWidth: lineWidth,
    );
    await _driverFor(device.connectionType).writeBytes(bytes);
  }

  @override
  Future<void> printBarcodeLabels({
    required List<({ReceiptImagePayload image, int copies})> labels,
    required LabelSize labelSize,
    required LabelPrinterLanguage language,
  }) async {
    final device = await getConnectedDevice();
    if (device == null) {
      throw const PosException('Printer ချိတ်ဆက်ထားခြင်း မရှိပါ။');
    }
    if (labels.isEmpty) {
      throw const PosException('Print ထုတ်မည့် Barcode စတစ်ကာ မရှိပါ။');
    }

    final driver = _driverFor(device.connectionType);
    if (language == LabelPrinterLanguage.tspl) {
      final tsplBytes = _tsplBuilder.buildBatchCommands(
        labels,
        labelSize: labelSize,
      );
      await driver.writeBytes(tsplBytes);
      return;
    }

    final escPosBytes = _receiptBuilder.buildLabelRasterBatch(labels);
    if (labels.length == 1 && labels.first.copies == 1) {
      await driver.writeImage(
        image: labels.first.image,
        escPosBytes: escPosBytes,
      );
    } else {
      await driver.writeBytes(escPosBytes);
    }
  }
}
