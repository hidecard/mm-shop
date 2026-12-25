package com.hidecard.mmshop

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.OutputStream
import java.util.UUID

/**
 * Own classic-Bluetooth SPP transport for thermal printers.
 *
 * Replaces the print_bluetooth_thermal plugin, whose write path
 * failed on Smith's MP211 (connect OK, write refused at byte 0,
 * 2026-12-25) while hiding the native error. Here every failure
 * reports the socket type tried and the exception message so the
 * Settings diagnostics screenshot tells the truth.
 *
 * Channel: com.hidecard.mmshop/spp_printer
 *  - isEnabled      -> Boolean
 *  - pairedDevices  -> List<Map{name, mac}>   (error: permission/off)
 *  - connect {mac}  -> Map{ok, socketType, error}
 *  - write {bytes}  -> Map{ok, bytesWritten, socketType, error}
 *  - disconnect     -> Boolean
 *  - isConnected    -> Boolean
 *
 * Connect tries, in order: secure RFCOMM (SPP UUID), insecure
 * RFCOMM (SPP UUID), reflection createInsecureRfcommSocket(1),
 * reflection createRfcommSocket(1). Cheap printer firmware often
 * accepts only one of these. Discovery is cancelled first
 * (active discovery makes RFCOMM connects fail/slow).
 */
class SppPrinterChannel(private val context: Context) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.hidecard.mmshop/spp_printer"
        private val SPP_UUID: UUID =
            UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

        fun register(engine: FlutterEngine, context: Context) {
            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
                .setMethodCallHandler(SppPrinterChannel(context))
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    // Serializes connect/write bodies; disconnect deliberately does
    // NOT take this lock so closing the socket can interrupt a
    // blocking connect/write.
    private val lock = Any()

    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var output: OutputStream? = null
    @Volatile private var socketType: String? = null
    @Volatile private var connectedMac: String? = null

    private fun adapter(): BluetoothAdapter? {
        val manager =
            context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isEnabled" -> result.success(adapter()?.isEnabled == true)
            "isConnected" -> result.success(socket?.isConnected == true)
            "pairedDevices" -> pairedDevices(result)
            "connect" -> {
                val mac = call.argument<String>("mac")
                if (mac.isNullOrBlank()) {
                    result.success(
                        mapOf("ok" to false, "error" to "missing mac")
                    )
                } else {
                    runAsync(result) { connect(mac) }
                }
            }
            "write" -> {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null) {
                    result.success(
                        mapOf(
                            "ok" to false,
                            "bytesWritten" to 0,
                            "error" to "missing bytes"
                        )
                    )
                } else {
                    runAsync(result) { write(bytes) }
                }
            }
            "disconnect" -> {
                closeSocket()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    /** Blocking Bluetooth work off the platform thread. */
    private fun runAsync(
        result: MethodChannel.Result,
        work: () -> Map<String, Any?>
    ) {
        Thread {
            val value: Map<String, Any?> = try {
                work()
            } catch (e: Exception) {
                mapOf(
                    "ok" to false,
                    "bytesWritten" to 0,
                    "error" to "${e.javaClass.simpleName}: ${e.message}"
                )
            }
            mainHandler.post { result.success(value) }
        }.start()
    }

    private fun pairedDevices(result: MethodChannel.Result) {
        val adapter = adapter()
        if (adapter == null || !adapter.isEnabled) {
            result.error("off", "Bluetooth is off or unavailable", null)
            return
        }
        try {
            val devices = adapter.bondedDevices ?: emptySet()
            result.success(
                devices.map { device ->
                    mapOf(
                        "name" to (safeName(device) ?: device.address),
                        "mac" to device.address
                    )
                }
            )
        } catch (e: SecurityException) {
            result.error("permission", "BLUETOOTH_CONNECT not granted: ${e.message}", null)
        }
    }

    private fun safeName(device: BluetoothDevice): String? = try {
        device.name
    } catch (e: SecurityException) {
        null
    }

    private fun closeSocket() {
        val out = output
        val sock = socket
        output = null
        socket = null
        socketType = null
        connectedMac = null
        try {
            out?.close()
        } catch (_: Exception) {
        }
        try {
            sock?.close()
        } catch (_: Exception) {
        }
    }

    private fun connect(mac: String): Map<String, Any?> {
        synchronized(lock) {
            closeSocket()
            val adapter = adapter()
                ?: return mapOf("ok" to false, "error" to "no Bluetooth adapter")
            if (!adapter.isEnabled) {
                return mapOf("ok" to false, "error" to "Bluetooth is off")
            }
            val device: BluetoothDevice = try {
                adapter.getRemoteDevice(mac)
            } catch (e: Exception) {
                return mapOf(
                    "ok" to false,
                    "error" to "bad address $mac: ${e.message}"
                )
            }
            // Active discovery slows/refuses RFCOMM connects.
            try {
                adapter.cancelDiscovery()
            } catch (_: SecurityException) {
                // Needs BLUETOOTH_SCAN on Android 12+; Dart requests
                // it, but a refusal here must not block printing.
            }

            // label -> socket factory, tried in order.
            val attempts: List<Pair<String, () -> BluetoothSocket>> = listOf(
                "secure" to { device.createRfcommSocketToServiceRecord(SPP_UUID) },
                "insecure" to {
                    device.createInsecureRfcommSocketToServiceRecord(SPP_UUID)
                },
                "reflection-insecure-1" to { reflectionSocket(device, true) },
                "reflection-secure-1" to { reflectionSocket(device, false) }
            )
            val errors = StringBuilder()
            for ((label, factory) in attempts) {
                var candidate: BluetoothSocket? = null
                try {
                    candidate = factory()
                    candidate.connect()
                    socket = candidate
                    output = candidate.outputStream
                    socketType = label
                    connectedMac = mac
                    return mapOf(
                        "ok" to true,
                        "socketType" to label,
                        "error" to null
                    )
                } catch (e: Exception) {
                    try {
                        candidate?.close()
                    } catch (_: Exception) {
                    }
                    if (errors.isNotEmpty()) errors.append("; ")
                    errors.append(label).append(": ")
                        .append(e.javaClass.simpleName)
                    if (!e.message.isNullOrBlank()) {
                        errors.append(" ").append(e.message)
                    }
                }
            }
            return mapOf(
                "ok" to false,
                "socketType" to null,
                "error" to errors.toString()
            )
        }
    }

    /**
     * Hidden-API channel-1 socket, the classic workaround for
     * printers whose SDP record does not resolve (MP211 class).
     */
    private fun reflectionSocket(
        device: BluetoothDevice,
        insecure: Boolean
    ): BluetoothSocket {
        val methodName =
            if (insecure) "createInsecureRfcommSocket" else "createRfcommSocket"
        val method = device.javaClass.getMethod(methodName, Integer.TYPE)
        return method.invoke(device, 1) as BluetoothSocket
    }

    private fun write(bytes: ByteArray): Map<String, Any?> {
        synchronized(lock) {
            val out = output
            val sock = socket
            if (out == null || sock == null || !sock.isConnected) {
                return mapOf(
                    "ok" to false,
                    "bytesWritten" to 0,
                    "socketType" to socketType,
                    "error" to "not connected"
                )
            }
            var written = 0
            try {
                // Paced small writes: cheap SPP printer buffers
                // (MP211 class) overflow and silently drop bytes
                // on a fast raster stream; dropped bytes mid-GS v 0
                // shift every following row into a noise rectangle
                // (Smith phone 2026-12-25). 128B + 15ms pacing is
                // ~8.5KB/s native (Dart adds its own chunk delay on
                // top, ~6KB/s end to end): a 30KB receipt takes
                // ~5s, under the print-head consumption rate. The
                // previous 256B/20ms still blacked out a real
                // receipt on the MP211 (v1.3.6, 2026-12-25).
                val chunkSize = 128
                while (written < bytes.size) {
                    val end = minOf(written + chunkSize, bytes.size)
                    out.write(bytes, written, end - written)
                    out.flush()
                    written = end
                    if (written < bytes.size) {
                        try {
                            Thread.sleep(15)
                        } catch (_: InterruptedException) {
                        }
                    }
                }
                return mapOf(
                    "ok" to true,
                    "bytesWritten" to written,
                    "socketType" to socketType,
                    "error" to null
                )
            } catch (e: IOException) {
                val type = socketType
                closeSocket()
                return mapOf(
                    "ok" to false,
                    "bytesWritten" to written,
                    "socketType" to type,
                    "error" to "${e.javaClass.simpleName}: ${e.message}"
                )
            } catch (e: Exception) {
                val type = socketType
                closeSocket()
                return mapOf(
                    "ok" to false,
                    "bytesWritten" to written,
                    "socketType" to type,
                    "error" to "${e.javaClass.simpleName}: ${e.message}"
                )
            }
        }
    }
}
