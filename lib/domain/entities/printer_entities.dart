import 'dart:typed_data';

enum PrinterConnectionType {
  bluetooth('BLUETOOTH', 'Bluetooth Printer'),
  usb('USB', 'USB Thermal Printer');

  const PrinterConnectionType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PrinterConnectionType fromApi(String raw) {
    return PrinterConnectionType.values.firstWhere(
      (t) => t.apiValue == raw.toUpperCase(),
      orElse: () => PrinterConnectionType.bluetooth,
    );
  }
}

/// Supported thermal receipt paper widths at 203 DPI.
enum ReceiptPaperSize {
  mm58(58, 384, '58mm'),
  mm80(80, 576, '80mm');

  const ReceiptPaperSize(this.widthMm, this.widthPx, this.label);

  final int widthMm;
  final int widthPx;
  final String label;

  static ReceiptPaperSize fromMm(int widthMm) {
    return widthMm >= 80 ? ReceiptPaperSize.mm80 : ReceiptPaperSize.mm58;
  }
}

/// Rendered receipt image bytes (PNG + raw RGBA bitmap) captured from Flutter widgets.
class ReceiptImagePayload {
  const ReceiptImagePayload({
    required this.pngBytes,
    required this.rgbaBytes,
    required this.widthPx,
    required this.heightPx,
    required this.paperWidthMm,
  });

  final Uint8List pngBytes;
  final Uint8List rgbaBytes;
  final int widthPx;
  final int heightPx;
  final int paperWidthMm;
}

class PrinterDevice {
  const PrinterDevice({
    required this.id,
    required this.name,
    required this.address,
    required this.connectionType,
    this.paperWidthMm = 58,
  });

  final String id;
  final String name;
  final String address;
  final PrinterConnectionType connectionType;
  final int paperWidthMm;

  ReceiptPaperSize get paperSize => ReceiptPaperSize.fromMm(paperWidthMm);

  PrinterDevice copyWith({int? paperWidthMm}) {
    return PrinterDevice(
      id: id,
      name: name,
      address: address,
      connectionType: connectionType,
      paperWidthMm: paperWidthMm ?? this.paperWidthMm,
    );
  }
}
