package com.rouxxel.asf.walknotification

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges `asf/walk_notification` (start/update/stop) and
 * `asf/walk_notification/actions` (pause/resume/stop/open) to
 * [WalkNotificationService].
 */
class WalkNotificationChannelHandler(private val context: Context) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val main = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null

    /** Registers both channels on [messenger]. */
    fun register(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also { it.setMethodCallHandler(this) }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also { it.setStreamHandler(this) }
    }

    /** Detaches the channels. The service keeps running until stopped or the task is removed. */
    fun dispose() {
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        WalkNotificationActions.buffer.detach()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                var replied = false
                WalkNotificationService.start(context, snapshotOf(call)) { ok ->
                    if (!replied) {
                        replied = true
                        result.success(ok)
                    }
                }
            }
            "update" -> {
                WalkNotificationService.update(snapshotOf(call))
                result.success(null)
            }
            "stop" -> {
                WalkNotificationService.stop(context)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun snapshotOf(call: MethodCall): WalkSnapshot =
        WalkSnapshot.fromMap(call.arguments as? Map<*, *>)

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        val sink = events ?: return
        WalkNotificationActions.buffer.attach { action ->
            if (Looper.myLooper() == Looper.getMainLooper()) sink.success(action)
            else main.post { sink.success(action) }
        }
    }

    override fun onCancel(arguments: Any?) {
        WalkNotificationActions.buffer.detach()
    }

    companion object {
        const val METHOD_CHANNEL = "asf/walk_notification"
        const val EVENT_CHANNEL = "asf/walk_notification/actions"

        /** Emits `"open"` when [intent] comes from tapping the notification body. */
        fun handleLaunchIntent(intent: Intent?) {
            if (intent?.action == WalkNotificationService.ACTION_OPEN) {
                WalkNotificationActions.buffer.emit(WalkNotificationActions.OPEN)
            }
        }
    }
}
