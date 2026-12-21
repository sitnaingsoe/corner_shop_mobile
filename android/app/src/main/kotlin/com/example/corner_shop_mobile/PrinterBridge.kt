package com.example.corner_shop_mobile

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothSocket
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.OutputStream
import java.util.Locale
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Native Bluetooth (Classic SPP + BLE) and USB thermal printer support for
 * the channels used by `lib/data/hardware/printer_driver.dart`:
 *  - `corner_shop_pos/printer_bluetooth`
 *  - `corner_shop_pos/printer_usb`
 *
 * Supported methods: scan, connect, disconnect, writeBytes, writeImage.
 */
class PrinterBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private val bluetoothChannel = MethodChannel(messenger, "corner_shop_pos/printer_bluetooth")
    private val usbChannel = MethodChannel(messenger, "corner_shop_pos/printer_usb")

    private class PendingPermission(
        val onGranted: () -> Unit,
        val onDenied: () -> Unit,
    )

    private val pendingPermissions = mutableMapOf<Int, PendingPermission>()
    private var nextRequestCode = 4200

    // ------------------------- Bluetooth state -------------------------

    private var bluetoothScanResult: MethodChannel.Result? = null
    private val bluetoothScanDevices = linkedMapOf<String, HashMap<String, Any>>()
    private var bluetoothScanRunning = false
    private var bluetoothScanReceiver: BroadcastReceiver? = null
    private var bluetoothLeCallback: ScanCallback? = null
    private var bluetoothScanTimeout: Runnable? = null

    private var classicSocket: BluetoothSocket? = null
    private var classicOutput: OutputStream? = null
    private var bleGatt: BluetoothGatt? = null
    private var bleWriteCharacteristic: BluetoothGattCharacteristic? = null
    @Volatile
    private var bleMtu: Int = 23
    @Volatile
    private var bleWriteLatch: CountDownLatch? = null

    // ------------------------- USB state -------------------------

    private var usbConnection: UsbDeviceConnection? = null
    private var usbOutputEndpoint: UsbEndpoint? = null
    private var usbPendingResult: MethodChannel.Result? = null
    private var usbPendingDevice: UsbDevice? = null
    private var usbPermissionReceiver: BroadcastReceiver? = null

    init {
        bluetoothChannel.setMethodCallHandler(::handleBluetoothCall)
        usbChannel.setMethodCallHandler(::handleUsbCall)
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray) {
        val pending = pendingPermissions.remove(requestCode) ?: return
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        if (granted) pending.onGranted() else pending.onDenied()
    }

    fun dispose() {
        finishBluetoothScan()
        unregisterUsbPermissionReceiver()
        ioExecutor.execute {
            disconnectBluetoothInternal()
            disconnectUsbInternal()
        }
        ioExecutor.shutdown()
        bluetoothChannel.setMethodCallHandler(null)
        usbChannel.setMethodCallHandler(null)
    }

    private fun main(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block() else mainHandler.post(block)
    }

    // ------------------------- Method channel dispatch -------------------------

    private fun handleBluetoothCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scan" -> handleBluetoothScan(result)
            "connect" -> handleBluetoothConnect(call, result)
            "disconnect" -> handleBluetoothDisconnect(result)
            "writeBytes" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    result.error("INVALID_ARG", "bytes is required", null)
                } else {
                    handleBluetoothWrite(bytes, result)
                }
            }
            "writeImage" -> {
                val bytes = extractImageBytes(call)
                if (bytes == null) {
                    result.error("INVALID_ARG", "escPosBytes or pngBytes is required", null)
                } else {
                    handleBluetoothWrite(bytes, result)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun handleUsbCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "scan" -> handleUsbScan(result)
            "connect" -> handleUsbConnect(call, result)
            "disconnect" -> handleUsbDisconnect(result)
            "writeBytes" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    result.error("INVALID_ARG", "bytes is required", null)
                } else {
                    handleUsbWrite(bytes, result)
                }
            }
            "writeImage" -> {
                val bytes = extractImageBytes(call)
                if (bytes == null) {
                    result.error("INVALID_ARG", "escPosBytes or pngBytes is required", null)
                } else {
                    handleUsbWrite(bytes, result)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun extractImageBytes(call: MethodCall): ByteArray? {
        val escPos = call.argument<ByteArray>("escPosBytes")
        if (escPos != null && escPos.isNotEmpty()) return escPos
        val png = call.argument<ByteArray>("pngBytes")
        if (png != null && png.isNotEmpty()) return png
        return null
    }

    // ------------------------- Permissions -------------------------

    private fun hasPermission(permission: String): Boolean =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun requestPermissions(
        permissions: Array<String>,
        onGranted: () -> Unit,
        onDenied: () -> Unit,
    ) {
        val missing = permissions.filterNot { hasPermission(it) }
        if (missing.isEmpty()) {
            onGranted()
            return
        }
        val code = nextRequestCode++
        pendingPermissions[code] = PendingPermission(onGranted, onDenied)
        activity.requestPermissions(missing.toTypedArray(), code)
    }

    private fun bluetoothScanPermissions(): Array<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }

    private fun bluetoothConnectPermissions(): Array<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            emptyArray()
        }

    // ------------------------- Bluetooth scan -------------------------

    private fun bluetoothAdapter(): BluetoothAdapter? {
        val manager = activity.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    private fun handleBluetoothScan(result: MethodChannel.Result) {
        if (bluetoothAdapter() == null) {
            result.error("NO_BLUETOOTH", "ဤစက်တွင် Bluetooth မရနိုင်ပါ။", null)
            return
        }
        requestPermissions(
            bluetoothScanPermissions(),
            onGranted = {
                val adapter = bluetoothAdapter()
                if (adapter == null) {
                    result.error("NO_BLUETOOTH", "ဤစက်တွင် Bluetooth မရနိုင်ပါ။", null)
                    return@requestPermissions
                }
                if (!adapter.isEnabled) {
                    result.error(
                        "BLUETOOTH_OFF",
                        "Bluetooth ပိတ်ထားပါသည်။ ဖွင့်ပြီး ထပ်ရှာပါ။",
                        null,
                    )
                    return@requestPermissions
                }
                if (bluetoothScanRunning) {
                    result.error("SCAN_RUNNING", "Printer ရှာဖွေနေဆဲ ဖြစ်ပါသည်။", null)
                    return@requestPermissions
                }
                startBluetoothScan(adapter, result)
            },
            onDenied = {
                result.error(
                    "PERMISSION_DENIED",
                    "Printer ရှာဖွေရန် Bluetooth ခွင့်ပြုချက် လိုအပ်ပါသည်။",
                    null,
                )
            },
        )
    }

    private fun startBluetoothScan(adapter: BluetoothAdapter, result: MethodChannel.Result) {
        bluetoothScanRunning = true
        bluetoothScanResult = result
        bluetoothScanDevices.clear()

        // 1. Paired (bonded) devices first.
        try {
            adapter.bondedDevices?.forEach { addBluetoothDevice(it, "classic") }
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }

        // 2. Bluetooth Classic discovery.
        try {
            val filter = IntentFilter(BluetoothDevice.ACTION_FOUND)
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action != BluetoothDevice.ACTION_FOUND) return
                    val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= 33) {
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                    }
                    if (device != null) addBluetoothDevice(device, "classic")
                }
            }
            bluetoothScanReceiver = receiver
            if (Build.VERSION.SDK_INT >= 33) {
                activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                activity.registerReceiver(receiver, filter)
            }
            adapter.startDiscovery()
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }

        // 3. Bluetooth Low Energy scan (finds BLE-only printers).
        try {
            val scanner = adapter.bluetoothLeScanner
            if (scanner != null) {
                val callback = object : ScanCallback() {
                    override fun onScanResult(callbackType: Int, scanResult: ScanResult?) {
                        scanResult?.device?.let { addBluetoothDevice(it, "ble") }
                    }

                    override fun onBatchScanResults(results: MutableList<ScanResult>?) {
                        results?.forEach { r -> r.device?.let { addBluetoothDevice(it, "ble") } }
                    }
                }
                bluetoothLeCallback = callback
                scanner.startScan(callback)
            }
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }

        val timeout = Runnable { finishBluetoothScan() }
        bluetoothScanTimeout = timeout
        mainHandler.postDelayed(timeout, SCAN_DURATION_MS)
    }

    private fun addBluetoothDevice(device: BluetoothDevice, source: String) {
        val address = device.address ?: return
        val name = try {
            device.name
        } catch (_: SecurityException) {
            null
        }
        val existing = bluetoothScanDevices[address]
        if (existing == null) {
            // Skip unnamed BLE beacons to keep the list clean.
            if (name.isNullOrBlank() && source == "ble") return
            bluetoothScanDevices[address] = hashMapOf(
                "id" to "bt-$address",
                "name" to (name?.takeIf { it.isNotBlank() } ?: "Bluetooth Printer $address"),
                "address" to address,
                "paperWidthMm" to 58,
            )
        } else if (!name.isNullOrBlank()) {
            existing["name"] = name
        }
    }

    private fun finishBluetoothScan() {
        if (!bluetoothScanRunning) return
        bluetoothScanRunning = false

        bluetoothScanTimeout?.let { mainHandler.removeCallbacks(it) }
        bluetoothScanTimeout = null

        try {
            bluetoothAdapter()?.cancelDiscovery()
        } catch (_: Exception) {
        }
        val leCallback = bluetoothLeCallback
        if (leCallback != null) {
            try {
                bluetoothAdapter()?.bluetoothLeScanner?.stopScan(leCallback)
            } catch (_: Exception) {
            }
        }
        bluetoothLeCallback = null

        bluetoothScanReceiver?.let { receiver ->
            try {
                activity.unregisterReceiver(receiver)
            } catch (_: Exception) {
            }
        }
        bluetoothScanReceiver = null

        val result = bluetoothScanResult
        bluetoothScanResult = null
        result?.success(ArrayList(bluetoothScanDevices.values))
    }

    // ------------------------- Bluetooth connect -------------------------

    private fun handleBluetoothConnect(call: MethodCall, result: MethodChannel.Result) {
        val adapter = bluetoothAdapter()
        if (adapter == null) {
            result.error("NO_BLUETOOTH", "ဤစက်တွင် Bluetooth မရနိုင်ပါ။", null)
            return
        }
        requestPermissions(
            bluetoothConnectPermissions(),
            onGranted = {
                val address = call.argument<String>("address")
                if (address.isNullOrBlank()) {
                    result.error("INVALID_ARG", "ပရင်တာ address မရှိပါ။", null)
                    return@requestPermissions
                }
                finishBluetoothScan()
                ioExecutor.execute {
                    val ok = try {
                        disconnectBluetoothInternal()
                        val device = adapter.getRemoteDevice(address)
                        val type = try {
                            device.type
                        } catch (_: SecurityException) {
                            BluetoothDevice.DEVICE_TYPE_UNKNOWN
                        }
                        var connected = false
                        if (type == BluetoothDevice.DEVICE_TYPE_CLASSIC ||
                            type == BluetoothDevice.DEVICE_TYPE_DUAL ||
                            type == BluetoothDevice.DEVICE_TYPE_UNKNOWN
                        ) {
                            connected = connectClassic(adapter, device)
                        }
                        if (!connected) {
                            connected = connectBle(device)
                        }
                        connected
                    } catch (_: Exception) {
                        false
                    }
                    main {
                        if (ok) {
                            result.success(null)
                        } else {
                            result.error(
                                "CONNECT_FAILED",
                                "Printer သို့ ချိတ်ဆက်၍ မရပါ။ ပရင်တာဖွင့်ထားတာ စစ်ပါ။",
                                null,
                            )
                        }
                    }
                }
            },
            onDenied = {
                result.error(
                    "PERMISSION_DENIED",
                    "Printer ချိတ်ဆက်ရန် Bluetooth ခွင့်ပြုချက် လိုအပ်ပါသည်။",
                    null,
                )
            },
        )
    }

    private fun connectClassic(adapter: BluetoothAdapter, device: BluetoothDevice): Boolean {
        var socket: BluetoothSocket? = null
        return try {
            try {
                adapter.cancelDiscovery()
            } catch (_: Exception) {
            }
            socket = device.createRfcommSocketToServiceRecord(SPP_UUID)
            socket.connect()
            classicSocket = socket
            classicOutput = socket.outputStream
            true
        } catch (_: Exception) {
            try {
                socket?.close()
            } catch (_: Exception) {
            }
            classicSocket = null
            classicOutput = null
            false
        }
    }

    private fun connectBle(device: BluetoothDevice): Boolean {
        val latch = CountDownLatch(1)
        val discovered = AtomicBoolean(false)

        val callback = object : BluetoothGattCallback() {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                if (newState == BluetoothProfile.STATE_CONNECTED &&
                    status == BluetoothGatt.GATT_SUCCESS
                ) {
                    try {
                        gatt.discoverServices()
                    } catch (_: Exception) {
                        latch.countDown()
                    }
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                    bleWriteLatch?.countDown()
                    latch.countDown()
                }
            }

            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    val characteristic = findWritableCharacteristic(gatt)
                    if (characteristic != null) {
                        bleWriteCharacteristic = characteristic
                        discovered.set(true)
                        try {
                            gatt.requestMtu(512)
                        } catch (_: Exception) {
                        }
                    }
                }
                latch.countDown()
            }

            override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
                if (status == BluetoothGatt.GATT_SUCCESS && mtu > 23) {
                    bleMtu = mtu
                }
            }

            override fun onCharacteristicWrite(
                gatt: BluetoothGatt,
                characteristic: BluetoothGattCharacteristic,
                status: Int,
            ) {
                bleWriteLatch?.countDown()
            }
        }

        val gatt = try {
            device.connectGatt(activity, false, callback, BluetoothDevice.TRANSPORT_LE)
        } catch (_: Exception) {
            null
        } ?: return false

        bleGatt = gatt
        bleMtu = 23
        bleWriteCharacteristic = null

        val finished = try {
            latch.await(BLE_CONNECT_TIMEOUT_MS, TimeUnit.MILLISECONDS)
        } catch (_: InterruptedException) {
            false
        }

        if (!finished || !discovered.get()) {
            try {
                gatt.disconnect()
                gatt.close()
            } catch (_: Exception) {
            }
            bleGatt = null
            bleWriteCharacteristic = null
            return false
        }
        return true
    }

    private fun findWritableCharacteristic(gatt: BluetoothGatt): BluetoothGattCharacteristic? {
        val writable = mutableListOf<BluetoothGattCharacteristic>()
        for (service in gatt.services) {
            for (characteristic in service.characteristics) {
                val properties = characteristic.properties
                val canWrite =
                    (properties and BluetoothGattCharacteristic.PROPERTY_WRITE) != 0 ||
                        (properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0
                if (canWrite) writable.add(characteristic)
            }
        }
        return writable.firstOrNull { it.uuid in PREFERRED_WRITE_UUIDS } ?: writable.firstOrNull()
    }

    private fun disconnectBluetoothInternal() {
        try {
            classicOutput?.flush()
        } catch (_: Exception) {
        }
        try {
            classicOutput?.close()
        } catch (_: Exception) {
        }
        classicOutput = null
        try {
            classicSocket?.close()
        } catch (_: Exception) {
        }
        classicSocket = null

        bleWriteLatch?.countDown()
        bleWriteLatch = null
        val gatt = bleGatt
        bleGatt = null
        bleWriteCharacteristic = null
        if (gatt != null) {
            try {
                gatt.disconnect()
                gatt.close()
            } catch (_: Exception) {
            }
        }
    }

    private fun handleBluetoothDisconnect(result: MethodChannel.Result) {
        finishBluetoothScan()
        ioExecutor.execute {
            disconnectBluetoothInternal()
            main { result.success(null) }
        }
    }

    private fun handleBluetoothWrite(bytes: ByteArray, result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                writeBluetoothInternal(bytes)
                main { result.success(null) }
            } catch (e: Exception) {
                main {
                    result.error(
                        "WRITE_FAILED",
                        e.message ?: "Printer သို့ Print ပို့ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။",
                        null,
                    )
                }
            }
        }
    }

    private fun writeBluetoothInternal(bytes: ByteArray) {
        val output = classicOutput
        if (output != null) {
            output.write(bytes)
            output.flush()
            return
        }
        val gatt = bleGatt
        val characteristic = bleWriteCharacteristic
        if (gatt != null && characteristic != null) {
            writeBleBytes(gatt, characteristic, bytes)
            return
        }
        throw IOException("Printer ချိတ်ဆက်ထားခြင်း မရှိပါ။")
    }

    private fun writeBleBytes(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
        bytes: ByteArray,
    ) {
        val chunkSize = maxOf(20, bleMtu - 3)
        var offset = 0
        while (offset < bytes.size) {
            val end = minOf(offset + chunkSize, bytes.size)
            val chunk = bytes.copyOfRange(offset, end)
            writeBleChunk(gatt, characteristic, chunk)
            offset = end
            try {
                Thread.sleep(BLE_CHUNK_DELAY_MS)
            } catch (_: InterruptedException) {
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun writeBleChunk(
        gatt: BluetoothGatt,
        characteristic: BluetoothGattCharacteristic,
        chunk: ByteArray,
    ) {
        val noResponse =
            (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0
        val writeType = if (noResponse) {
            BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
        } else {
            BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        }

        val latch = CountDownLatch(1)
        bleWriteLatch = latch

        val started: Boolean = if (Build.VERSION.SDK_INT >= 33) {
            gatt.writeCharacteristic(characteristic, chunk, writeType) == BluetoothGatt.GATT_SUCCESS
        } else {
            characteristic.writeType = writeType
            characteristic.value = chunk
            gatt.writeCharacteristic(characteristic)
        }

        if (!started) {
            bleWriteLatch = null
            throw IOException("BLE Print ပို့၍ မရပါ။")
        }

        if (!noResponse) {
            val done = try {
                latch.await(BLE_WRITE_TIMEOUT_MS, TimeUnit.MILLISECONDS)
            } catch (_: InterruptedException) {
                false
            }
            bleWriteLatch = null
            if (!done) throw IOException("BLE Print ပို့ရာတွင် အချိန်ကုန်သွားပါသည်။")
        } else {
            bleWriteLatch = null
        }
    }

    // ------------------------- USB -------------------------

    private fun usbManager(): UsbManager? =
        activity.getSystemService(Context.USB_SERVICE) as? UsbManager

    private fun handleUsbScan(result: MethodChannel.Result) {
        val manager = usbManager()
        if (manager == null) {
            result.error("NO_USB", "ဤစက်တွင် USB မရနိုင်ပါ။", null)
            return
        }
        val devices = ArrayList<HashMap<String, Any>>()
        try {
            for (device in manager.deviceList.values) {
                val usbInterface = findPrinterInterface(device) ?: continue
                devices.add(usbDeviceToMap(device, usbInterface))
            }
        } catch (_: Exception) {
        }
        result.success(devices)
    }

    private fun findPrinterInterface(device: UsbDevice): UsbInterface? {
        var vendorFallback: UsbInterface? = null
        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            var hasBulkOut = false
            for (e in 0 until iface.endpointCount) {
                val endpoint = iface.getEndpoint(e)
                if (endpoint.type == UsbConstants.USB_ENDPOINT_XFER_BULK &&
                    endpoint.direction == UsbConstants.USB_DIR_OUT
                ) {
                    hasBulkOut = true
                    break
                }
            }
            if (!hasBulkOut) continue
            if (iface.interfaceClass == UsbConstants.USB_CLASS_PRINTER) return iface
            if (iface.interfaceClass == UsbConstants.USB_CLASS_VENDOR_SPEC && vendorFallback == null) {
                vendorFallback = iface
            }
        }
        return vendorFallback
    }

    private fun usbAddressKey(device: UsbDevice): String =
        String.format(Locale.US, "%04x:%04x", device.vendorId, device.productId)

    private fun usbDeviceToMap(device: UsbDevice, iface: UsbInterface): HashMap<String, Any> {
        val productName = try {
            device.productName
        } catch (_: Exception) {
            null
        }
        val name = productName?.takeIf { it.isNotBlank() }
            ?: "USB Printer (${usbAddressKey(device)})"
        return hashMapOf(
            "id" to "usb-${device.deviceId}",
            "name" to name,
            "address" to usbAddressKey(device),
            "paperWidthMm" to 58,
        )
    }

    private fun findUsbDevice(manager: UsbManager, id: String?, address: String): UsbDevice? {
        val devices = manager.deviceList.values
        if (!id.isNullOrBlank()) {
            devices.firstOrNull { "usb-${it.deviceId}" == id }?.let { return it }
        }
        val parts = address.split(":")
        if (parts.size == 2) {
            val vendorId = parts[0].toIntOrNull(16)
            val productId = parts[1].toIntOrNull(16)
            if (vendorId != null && productId != null) {
                return devices.firstOrNull {
                    it.vendorId == vendorId && it.productId == productId
                }
            }
        }
        return null
    }

    private fun handleUsbConnect(call: MethodCall, result: MethodChannel.Result) {
        val manager = usbManager()
        if (manager == null) {
            result.error("NO_USB", "ဤစက်တွင် USB မရနိုင်ပါ။", null)
            return
        }
        val address = call.argument<String>("address") ?: ""
        val id = call.argument<String>("id")
        val device = findUsbDevice(manager, id, address)
        if (device == null) {
            result.error("USB_NOT_FOUND", "USB ပရင်တာ မတွေ့ပါ။ ပြန်ရှာပါ။", null)
            return
        }
        if (manager.hasPermission(device)) {
            connectUsbInternal(manager, device, result)
        } else {
            requestUsbPermission(manager, device, result)
        }
    }

    private fun requestUsbPermission(
        manager: UsbManager,
        device: UsbDevice,
        result: MethodChannel.Result,
    ) {
        if (usbPendingResult != null) {
            result.error("USB_BUSY", "USB ခွင့်ပြုချက် တောင်းနေဆဲ ဖြစ်ပါသည်။", null)
            return
        }
        usbPendingResult = result
        usbPendingDevice = device

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != ACTION_USB_PERMISSION) return
                val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                val pendingDevice = usbPendingDevice
                val pendingResult = usbPendingResult
                unregisterUsbPermissionReceiver()
                usbPendingResult = null
                usbPendingDevice = null
                if (granted && pendingDevice != null && pendingResult != null) {
                    connectUsbInternal(manager, pendingDevice, pendingResult)
                } else {
                    pendingResult?.error(
                        "USB_PERMISSION_DENIED",
                        "USB ပရင်တာ သုံးရန် ခွင့်ပြုချက် လိုအပ်ပါသည်။",
                        null,
                    )
                }
            }
        }
        usbPermissionReceiver = receiver
        val filter = IntentFilter(ACTION_USB_PERMISSION)
        if (Build.VERSION.SDK_INT >= 33) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            activity.registerReceiver(receiver, filter)
        }

        val intent = Intent(ACTION_USB_PERMISSION).setPackage(activity.packageName)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pendingIntent = PendingIntent.getBroadcast(activity, 0, intent, flags)
        manager.requestPermission(device, pendingIntent)
    }

    private fun unregisterUsbPermissionReceiver() {
        usbPermissionReceiver?.let { receiver ->
            try {
                activity.unregisterReceiver(receiver)
            } catch (_: Exception) {
            }
        }
        usbPermissionReceiver = null
    }

    private fun connectUsbInternal(
        manager: UsbManager,
        device: UsbDevice,
        result: MethodChannel.Result,
    ) {
        ioExecutor.execute {
            try {
                disconnectUsbInternal()
                val iface = findPrinterInterface(device)
                    ?: throw IllegalStateException("USB ပရင်တာ interface မတွေ့ပါ။")
                val connection = manager.openDevice(device)
                    ?: throw IllegalStateException("USB ပရင်တာကို ဖွင့်၍ မရပါ။")
                if (!connection.claimInterface(iface, true)) {
                    connection.close()
                    throw IllegalStateException("USB interface ကို မသိမ်းနိုင်ပါ။")
                }
                var out: UsbEndpoint? = null
                for (i in 0 until iface.endpointCount) {
                    val endpoint = iface.getEndpoint(i)
                    if (endpoint.type == UsbConstants.USB_ENDPOINT_XFER_BULK &&
                        endpoint.direction == UsbConstants.USB_DIR_OUT
                    ) {
                        out = endpoint
                        break
                    }
                }
                if (out == null) {
                    connection.close()
                    throw IllegalStateException("USB OUT endpoint မတွေ့ပါ။")
                }
                usbConnection = connection
                usbOutputEndpoint = out
                main { result.success(null) }
            } catch (e: Exception) {
                main {
                    result.error(
                        "USB_CONNECT_FAILED",
                        e.message ?: "USB ပရင်တာနှင့် ချိတ်ဆက်၍ မရပါ။",
                        null,
                    )
                }
            }
        }
    }

    private fun disconnectUsbInternal() {
        val connection = usbConnection
        usbConnection = null
        usbOutputEndpoint = null
        try {
            connection?.close()
        } catch (_: Exception) {
        }
    }

    private fun handleUsbDisconnect(result: MethodChannel.Result) {
        ioExecutor.execute {
            disconnectUsbInternal()
            main { result.success(null) }
        }
    }

    private fun handleUsbWrite(bytes: ByteArray, result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                writeUsbBytes(bytes)
                main { result.success(null) }
            } catch (e: Exception) {
                main {
                    result.error(
                        "USB_WRITE_FAILED",
                        e.message ?: "USB Printer သို့ Print ပို့ရာတွင် အမှားဖြစ်ပေါ်နေပါသည်။",
                        null,
                    )
                }
            }
        }
    }

    private fun writeUsbBytes(bytes: ByteArray) {
        val connection = usbConnection ?: throw IOException("USB ပရင်တာ ချိတ်ဆက်ထားခြင်း မရှိပါ။")
        val endpoint = usbOutputEndpoint ?: throw IOException("USB OUT endpoint မရှိပါ။")
        var offset = 0
        while (offset < bytes.size) {
            val length = minOf(USB_CHUNK_SIZE, bytes.size - offset)
            val chunk = bytes.copyOfRange(offset, offset + length)
            val sent = connection.bulkTransfer(endpoint, chunk, length, USB_WRITE_TIMEOUT_MS)
            if (sent <= 0) {
                throw IOException("USB Print ပို့၍ မရပါ။")
            }
            offset += sent
        }
    }

    companion object {
        private const val SCAN_DURATION_MS = 6000L
        private const val BLE_CONNECT_TIMEOUT_MS = 12000L
        private const val BLE_WRITE_TIMEOUT_MS = 3000L
        private const val BLE_CHUNK_DELAY_MS = 12L
        private const val USB_CHUNK_SIZE = 4096
        private const val USB_WRITE_TIMEOUT_MS = 5000
        private const val ACTION_USB_PERMISSION = "com.example.corner_shop_mobile.USB_PERMISSION"

        private val SPP_UUID: UUID =
            UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

        private val PREFERRED_WRITE_UUIDS: Set<UUID> = setOf(
            UUID.fromString("0000ff02-0000-1000-8000-00805f9b34fb"),
            UUID.fromString("0000ffe1-0000-1000-8000-00805f9b34fb"),
            UUID.fromString("49535343-8841-43f4-a8d4-ecbe34729bb3"),
            UUID.fromString("00002af1-0000-1000-8000-00805f9b34fb"),
        )
    }
}
