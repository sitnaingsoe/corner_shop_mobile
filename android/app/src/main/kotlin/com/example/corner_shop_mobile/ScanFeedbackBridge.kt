package com.example.corner_shop_mobile

import android.content.Context
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Native audio beep and haptic vibration feedback for POS barcode scanning on
 * channel `corner_shop_pos/scan_feedback`.
 */
class ScanFeedbackBridge(
    context: Context,
    messenger: BinaryMessenger,
) {
    private val appContext = context.applicationContext
    private val channel = MethodChannel(messenger, "corner_shop_pos/scan_feedback")

    private var toneGenerator: ToneGenerator? = try {
        ToneGenerator(AudioManager.STREAM_NOTIFICATION, 85)
    } catch (_: Throwable) {
        null
    }

    init {
        channel.setMethodCallHandler(::handleCall)
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        val playSound = call.argument<Boolean>("sound") ?: true
        val vibrate = call.argument<Boolean>("vibrate") ?: true

        when (call.method) {
            "playSuccess" -> {
                if (playSound) {
                    playTone(ToneGenerator.TONE_PROP_BEEP, 90)
                }
                if (vibrate) {
                    vibrateSuccess()
                }
                result.success(null)
            }
            "playError" -> {
                if (playSound) {
                    playTone(ToneGenerator.TONE_PROP_NACK, 160)
                }
                if (vibrate) {
                    vibrateError()
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun playTone(toneType: Int, durationMs: Int) {
        try {
            val generator = toneGenerator ?: ToneGenerator(AudioManager.STREAM_NOTIFICATION, 85).also {
                toneGenerator = it
            }
            generator.startTone(toneType, durationMs)
        } catch (_: Throwable) {
            // Ignore audio hardware failures (e.g. DND / silent audio routing).
        }
    }

    private fun resolveVibrator(): Vibrator? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val manager = appContext.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                manager?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                appContext.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun vibrateSuccess() {
        try {
            val vibrator = resolveVibrator() ?: return
            if (!vibrator.hasVibrator()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createOneShot(50L, VibrationEffect.DEFAULT_AMPLITUDE),
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(50L)
            }
        } catch (_: Throwable) {
            // Ignore vibration failures.
        }
    }

    private fun vibrateError() {
        try {
            val vibrator = resolveVibrator() ?: return
            if (!vibrator.hasVibrator()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createWaveform(longArrayOf(0L, 60L, 50L, 90L), -1),
                )
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(longArrayOf(0L, 60L, 50L, 90L), -1)
            }
        } catch (_: Throwable) {
            // Ignore vibration failures.
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        try {
            toneGenerator?.release()
        } catch (_: Throwable) {
            // Ignore release errors.
        }
        toneGenerator = null
    }
}
