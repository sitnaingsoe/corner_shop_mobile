import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Buffers rapid HID keyboard scanner input ending with Enter into barcode strings.
class BarcodeInputBuffer {
  BarcodeInputBuffer({
    this.maxInterKeyDelay = const Duration(milliseconds: 400),
    this.minLength = 2,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration maxInterKeyDelay;
  final int minLength;
  final DateTime Function() _clock;

  final StringBuffer _buffer = StringBuffer();
  DateTime? _lastKeyAt;

  void clear() {
    _buffer.clear();
    _lastKeyAt = null;
  }

  /// Processes a [KeyEvent] and returns the completed barcode on Enter, or null.
  String? handleKeyEvent(KeyEvent event, {bool isModifierPressed = false}) {
    if (event is! KeyDownEvent) return null;
    if (isModifierPressed) return null;

    final now = _clock();
    if (_lastKeyAt != null && now.difference(_lastKeyAt!) > maxInterKeyDelay) {
      clear();
    }

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final scanned = _buffer.toString().trim();
      clear();
      if (scanned.length >= minLength) {
        return scanned;
      }
      return null;
    }

    final char = _extractPrintableChar(event);
    if (char == null) return null;

    _buffer.write(char);
    _lastKeyAt = now;
    return null;
  }

  static String? _extractPrintableChar(KeyDownEvent event) {
    final rawChar = event.character;
    if (rawChar != null && rawChar.length == 1) {
      final code = rawChar.codeUnitAt(0);
      if (code >= 0x21 && code <= 0x7E) {
        return rawChar;
      }
    }

    final key = event.logicalKey;
    final numpadDigit = _numpadDigitFor(key);
    if (numpadDigit != null) return numpadDigit;

    final label = key.keyLabel;
    if (label.length == 1) {
      final code = label.codeUnitAt(0);
      if (code >= 0x21 && code <= 0x7E) {
        return label;
      }
    }
    return null;
  }

  static String? _numpadDigitFor(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.numpad0) return '0';
    if (key == LogicalKeyboardKey.numpad1) return '1';
    if (key == LogicalKeyboardKey.numpad2) return '2';
    if (key == LogicalKeyboardKey.numpad3) return '3';
    if (key == LogicalKeyboardKey.numpad4) return '4';
    if (key == LogicalKeyboardKey.numpad5) return '5';
    if (key == LogicalKeyboardKey.numpad6) return '6';
    if (key == LogicalKeyboardKey.numpad7) return '7';
    if (key == LogicalKeyboardKey.numpad8) return '8';
    if (key == LogicalKeyboardKey.numpad9) return '9';
    return null;
  }
}

/// Listens globally via [HardwareKeyboard] for USB/Bluetooth HID barcode scanners
/// even when no [TextField] has focus, while yielding to active text inputs.
class HidBarcodeListener extends StatefulWidget {
  const HidBarcodeListener({
    super.key,
    required this.onBarcodeScanned,
    required this.child,
    this.enabled = true,
  });

  final ValueChanged<String> onBarcodeScanned;
  final Widget child;
  final bool enabled;

  @override
  State<HidBarcodeListener> createState() => _HidBarcodeListenerState();
}

class _HidBarcodeListenerState extends State<HidBarcodeListener> {
  final BarcodeInputBuffer _buffer = BarcodeInputBuffer();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void didUpdateWidget(covariant HidBarcodeListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && oldWidget.enabled) {
      _buffer.clear();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    super.dispose();
  }

  bool _hasEditableTextFocus() {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return false;
    if (focusContext.widget is EditableText) return true;
    return focusContext.findAncestorStateOfType<EditableTextState>() != null;
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted || !widget.enabled) return false;

    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      _buffer.clear();
      return false;
    }

    if (_hasEditableTextFocus()) {
      _buffer.clear();
      return false;
    }

    final hw = HardwareKeyboard.instance;
    final modifierPressed =
        hw.isControlPressed || hw.isAltPressed || hw.isMetaPressed;
    final scanned = _buffer.handleKeyEvent(
      event,
      isModifierPressed: modifierPressed,
    );
    if (scanned != null) {
      widget.onBarcodeScanned(scanned);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
