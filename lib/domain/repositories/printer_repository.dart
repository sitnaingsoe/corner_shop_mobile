import '../entities/pos_enums.dart';
import '../entities/printer_entities.dart';
import '../entities/sale_entities.dart';
import '../entities/shift_entities.dart';

abstract class PrinterRepository {
  Future<List<PrinterDevice>> scanDevices();

  Future<PrinterDevice?> getConnectedDevice();

  Future<void> connect(PrinterDevice device);

  Future<void> setPaperWidth(int paperWidthMm);

  Future<void> disconnect();

  Future<void> printReceipt(
    SaleReceipt receipt, {
    ReceiptImagePayload? imagePayload,
  });

  Future<void> printShiftReport(
    ShiftReportSummary report, {
    ReceiptImagePayload? imagePayload,
  });

  Future<void> printTestPage({
    required String shopName,
    required String counterName,
    ReceiptImagePayload? imagePayload,
  });

  Future<void> printBarcodeLabels({
    required List<({ReceiptImagePayload image, int copies})> labels,
    required LabelSize labelSize,
    required LabelPrinterLanguage language,
  });
}
