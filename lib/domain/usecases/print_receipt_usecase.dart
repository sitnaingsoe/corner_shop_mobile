import '../entities/printer_entities.dart';
import '../entities/sale_entities.dart';
import '../errors/pos_failure.dart';
import '../repositories/printer_repository.dart';

class PrintReceiptUseCase {
  const PrintReceiptUseCase(this._printerRepository);

  final PrinterRepository _printerRepository;

  Future<void> execute(
    SaleReceipt receipt, {
    ReceiptImagePayload? imagePayload,
  }) async {
    final connected = await _printerRepository.getConnectedDevice();
    if (connected == null) {
      throw const PosException(
        'Printer ချိတ်ဆက်ထားခြင်း မရှိသေးပါ။ Printer Settings မှ ချိတ်ဆက်ပါ။',
      );
    }
    await _printerRepository.printReceipt(receipt, imagePayload: imagePayload);
  }
}
