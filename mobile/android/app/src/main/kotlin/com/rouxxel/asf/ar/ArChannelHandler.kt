package com.rouxxel.asf.ar

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Bridges the `asf/ar` method channel and `asf/ar/events` event channel to
 * [ArScanSession]. Blocking ARCore work runs on a single background thread; results
 * and events are delivered on the main thread.
 */
class ArChannelHandler(private val context: Context) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val main = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "asf-ar-control") }
    private var sink: EventChannel.EventSink? = null
    private var scan: ArScanSession? = null // touched only on [executor]

    /** Registers both channels on [messenger]. */
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler(this)
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(this)
    }

    /** Releases a running scan. Call when the engine detaches. */
    fun dispose() {
        executor.execute {
            scan?.abort()
            scan = null
        }
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSupported" -> run(result) {
                val (arcore, depth) = ArScanSession.probe(context)
                mapOf("arcore" to arcore, "depth" to depth)
            }
            "startScan" -> run(result) { startScan(); null }
            "stopScan" -> run(result) { stopScan() }
            else -> result.notImplemented()
        }
    }

    private fun startScan() {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            throw ArScanException("camera_permission", "Camera permission is not granted")
        }
        if (scan != null) throw ArScanException("already_scanning", "A scan is already running")
        val session = ArScanSession(context) { event -> main.post { sink?.success(event) } }
        session.start()
        scan = session
    }

    private fun stopScan(): Map<String, Any> {
        val session = scan ?: throw ArScanException("not_scanning", "No scan is running")
        scan = null
        val out = session.stop()
        return mapOf("glbPath" to out.glbPath, "sizeBytes" to out.sizeBytes)
    }

    private fun run(result: MethodChannel.Result, block: () -> Any?) {
        try {
            executor.execute {
                try {
                    val value = block()
                    main.post { result.success(value) }
                } catch (e: ArScanException) {
                    main.post { result.error(e.code, e.message, null) }
                } catch (e: Throwable) {
                    main.post { result.error("internal", e.javaClass.simpleName, null) }
                }
            }
        } catch (e: java.util.concurrent.RejectedExecutionException) {
            result.error("internal", "AR handler disposed", null)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    companion object {
        const val METHOD_CHANNEL = "asf/ar"
        const val EVENT_CHANNEL = "asf/ar/events"
    }
}