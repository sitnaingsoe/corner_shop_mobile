package com.example.corner_shop_mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var printerBridge: PrinterBridge? = null
    private var scanFeedbackBridge: ScanFeedbackBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        printerBridge = PrinterBridge(this, messenger)
        scanFeedbackBridge = ScanFeedbackBridge(this, messenger)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        printerBridge?.onRequestPermissionsResult(requestCode, grantResults)
    }

    override fun onDestroy() {
        printerBridge?.dispose()
        printerBridge = null
        scanFeedbackBridge?.dispose()
        scanFeedbackBridge = null
        super.onDestroy()
    }
}
