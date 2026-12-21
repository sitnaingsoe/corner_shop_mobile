import 'package:flutter/services.dart';

import '../../domain/entities/printer_entities.dart';
import '../../domain/errors/pos_failure.dart';

/// Abstraction over Bluetooth and USB thermal printer transports.
abstract class HardwarePrinterDriver {
  PrinterConnectionType get connectionType;

  Future<List<PrinterDevice>> scanDevices();

  Future<void> connect(PrinterDevice device);

  Future<void> disconnect();

  Future<void> writeBytes(List<int> bytes);

  Future<void> writeImage({
    required ReceiptImagePayload image,
    required List<int> escPosBytes,
  });
}

class MethodChannelPrinterDriver implements HardwarePrinterDriver {
  MethodChannelPrinterDriver({
    required this.connectionType,
    MethodChannel? channel,
    List<PrinterDevice>? fallbackDevices,
  }) : _channel =
           channel ??
           MethodChannel(
             'corner_shop_pos/printer_${connectionType.apiValue.toLowerCase()}',
           ),
       _fallbackDevices =
           fallbackDevices ?? _defaultDemoDevices(connectionType);

  @override
  final PrinterConnectionType connectionType;
  final MethodChannel _channel;
  final List<PrinterDevice> _fallbackDevices;
  PrinterDevice? _connected;
  final List<List<int>> sentJobs = [];
  final List<ReceiptImagePayload> sentImages = [];

  static List<PrinterDevice> _defaultDemoDevices(PrinterConnectionType type) {
    if (type == PrinterConnectionType.bluetooth) {
      return const [
        PrinterDevice(
          id: 'bt-xprinter-58',
          name: 'Xprinter XP-58IIH (Bluetooth)',
          address: '00:11:22:33:44:55',
          connectionType: PrinterConnectionType.bluetooth,
          paperWidthMm: 58,
        ),
      ];
    }
    return const [
      PrinterDevice(
        id: 'usb-epson-80',
        name: 'POS-80 Thermal Printer (USB)',
        address: 'USB001',
        connectionType: PrinterConnectionType.usb,
        paperWidthMm: 80,
      ),
    ];
  }

  @override
  Future<List<PrinterDevice>> scanDevices() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('scan');
      if (raw != null) {
        return raw
            .cast<Map<dynamic, dynamic>>()
            .map(
              (m) => PrinterDevice(
                id: m['id'] as String,
                name: m['name'] as String,
                address: m['address'] as String,
                connectionType: connectionType,
                paperWidthMm: (m['paperWidthMm'] as num?)?.toInt() ?? 58,
              ),
            )
            .toList();
      }
    } on MissingPluginException {
      return _fallbackDevices;
    } on PlatformException catch (e) {
      throw PosException(
        e.message ?? 'Printer ရှာဖွေရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
      );
    } catch (_) {
      throw const PosException('Printer ရှာဖွေရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။');
    }
    return _fallbackDevices;
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    try {
      await _channel.invokeMethod<void>('connect', {
        'id': device.id,
        'address': device.address,
      });
      _connected = device;
    } on MissingPluginException {
      // Virtual/demo fallback when running without native Bluetooth/USB platform channel.
      _connected = device;
    } catch (_) {
      throw PosException('${device.name} သို့ ချိတ်ဆက်၍ မရပါ။');
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await _channel.invokeMethod<void>('disconnect');
    } on MissingPluginException {
      // Ignore in virtual/demo mode.
    } finally {
      _connected = null;
    }
  }

  @override
  Future<void> writeBytes(List<int> bytes) async {
    if (_connected == null) {
      throw const PosException('Printer ချိတ်ဆက်ထားခြင်း မရှိပါ။');
    }
    sentJobs.add(bytes);
    try {
      await _channel.invokeMethod<void>('writeBytes', {
        'bytes': Uint8List.fromList(bytes),
      });
    } on MissingPluginException {
      // Successfully buffered in virtual/demo mode.
    } catch (_) {
      throw const PosException(
        'Printer သို့ Print ပို့ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
      );
    }
  }

  @override
  Future<void> writeImage({
    required ReceiptImagePayload image,
    required List<int> escPosBytes,
  }) async {
    if (_connected == null) {
      throw const PosException('Printer ချိတ်ဆက်ထားခြင်း မရှိပါ။');
    }
    sentImages.add(image);
    sentJobs.add(escPosBytes);
    try {
      await _channel.invokeMethod<void>('writeImage', {
        'pngBytes': image.pngBytes,
        'escPosBytes': Uint8List.fromList(escPosBytes),
        'widthPx': image.widthPx,
        'heightPx': image.heightPx,
        'paperWidthMm': image.paperWidthMm,
      });
    } on MissingPluginException {
      // Fallback to raw ESC/POS raster bytes channel if native side only handles writeBytes.
      try {
        await _channel.invokeMethod<void>('writeBytes', {
          'bytes': Uint8List.fromList(escPosBytes),
        });
      } on MissingPluginException {
        // Successfully buffered in virtual/demo mode.
      } catch (_) {
        throw const PosException(
          'Printer သို့ Print ပို့ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
        );
      }
    } catch (_) {
      throw const PosException(
        'Printer သို့ Print ပို့ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။',
      );
    }
  }
}
