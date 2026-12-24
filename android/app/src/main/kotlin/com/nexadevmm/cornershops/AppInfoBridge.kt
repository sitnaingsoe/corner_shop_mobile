package com.nexadevmm.cornershops

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Provides app version metadata and safe external HTTPS URL launching on
 * channel `corner_shop_pos/app_info` without extra plugin dependencies.
 */
class AppInfoBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "corner_shop_pos/app_info")

    init {
        channel.setMethodCallHandler(::handleCall)
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getVersionInfo" -> {
                try {
                    val pm = context.packageManager
                    val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        pm.getPackageInfo(
                            context.packageName,
                            PackageManager.PackageInfoFlags.of(0),
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        pm.getPackageInfo(context.packageName, 0)
                    }
                    val buildNumber = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        info.longVersionCode.toInt()
                    } else {
                        @Suppress("DEPRECATION")
                        info.versionCode
                    }
                    result.success(
                        hashMapOf(
                            "versionName" to (info.versionName ?: "1.0.0"),
                            "buildNumber" to buildNumber,
                        ),
                    )
                } catch (e: Exception) {
                    result.error("VERSION_ERROR", e.message, null)
                }
            }
            "openUrl" -> {
                val url = call.argument<String>("url")?.trim() ?: ""
                if (!url.startsWith("https://")) {
                    result.error("INVALID_URL", "Only HTTPS URLs are allowed.", null)
                    return
                }
                try {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    context.startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("OPEN_URL_ERROR", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}
