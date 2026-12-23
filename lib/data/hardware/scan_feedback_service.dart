import 'package:flutter/services.dart';

/// Audio beep + haptic vibration feedback triggered when scanning barcodes.
abstract class ScanFeedbackService {
  const ScanFeedbackService();

  Future<void> playSuccess({bool soundEnabled = true, bool vibrate = true});

  Future<void> playError({bool soundEnabled = true, bool vibrate = true});
}

/// Platform implementation backed by `corner_shop_pos/scan_feedback` on Android
/// (using native ToneGenerator + Vibrator) with automatic Flutter fallback to
/// [HapticFeedback] and [SystemSound] on iOS/desktop/tests.
class PlatformScanFeedbackService extends ScanFeedbackService {
  const PlatformScanFeedbackService({MethodChannel? channel})
    : _channel = channel ?? _defaultChannel;

  static const MethodChannel _defaultChannel = MethodChannel(
    'corner_shop_pos/scan_feedback',
  );

  final MethodChannel _channel;

  @override
  Future<void> playSuccess({
    bool soundEnabled = true,
    bool vibrate = true,
  }) async {
    try {
      await _channel.invokeMethod<void>('playSuccess', {
        'sound': soundEnabled,
        'vibrate': vibrate,
      });
      return;
    } on MissingPluginException {
      // Fall back to Flutter system haptics/sound below.
    } on PlatformException {
      // Fall back to Flutter system haptics/sound below.
    }

    try {
      if (vibrate) {
        await HapticFeedback.mediumImpact();
      }
      if (soundEnabled) {
        await SystemSound.play(SystemSoundType.click);
      }
    } catch (_) {
      // Safe no-op in headless environments.
    }
  }

  @override
  Future<void> playError({
    bool soundEnabled = true,
    bool vibrate = true,
  }) async {
    try {
      await _channel.invokeMethod<void>('playError', {
        'sound': soundEnabled,
        'vibrate': vibrate,
      });
      return;
    } on MissingPluginException {
      // Fall back to Flutter system haptics/sound below.
    } on PlatformException {
      // Fall back to Flutter system haptics/sound below.
    }

    try {
      if (vibrate) {
        await HapticFeedback.heavyImpact();
      }
      if (soundEnabled) {
        await SystemSound.play(SystemSoundType.alert);
      }
    } catch (_) {
      // Safe no-op in headless environments.
    }
  }
}
