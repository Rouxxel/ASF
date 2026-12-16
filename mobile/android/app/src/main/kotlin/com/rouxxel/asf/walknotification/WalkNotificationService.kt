package com.rouxxel.asf.walknotification

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.widget.RemoteViews
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.rouxxel.asf.MainActivity
import com.rouxxel.asf.R

/**
 * Foreground service that shows the live walk notification (ARCHITECTURE.md 7.5).
 * Values come from [WalkSnapshot]s pushed by Dart; the keys and the body emit
 * actions through [WalkNotificationActions].
 *
 * All companion functions must be called on the main thread.
 */
class WalkNotificationService : Service() {

    private var inForeground = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> handleStart()
            ACTION_KEY -> intent.getStringExtra(EXTRA_KEY)?.let { WalkNotificationActions.buffer.emit(it) }
            else -> if (!inForeground) stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        shutDown()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        removeNotification()
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun handleStart() {
        val callback = pendingStart
        pendingStart = null
        main.removeCallbacks(startTimeout)
        if (callback == null) {
            // The start request timed out or was cancelled by stop().
            if (!inForeground) stopSelf()
            return
        }
        if (inForeground) {
            render()
            callback(true)
            return
        }
        val ok = enterForeground()
        if (!ok) stopSelf()
        callback(ok)
    }

    private fun enterForeground(): Boolean {
        val types = foregroundTypes()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && types == 0) return false
        return try {
            ensureChannel()
            ServiceCompat.startForeground(this, NOTIFICATION_ID, buildNotification(), types)
            inForeground = true
            true
        } catch (e: SecurityException) {
            false
        } catch (e: IllegalStateException) {
            // Includes ForegroundServiceStartNotAllowedException (Android 12+).
            false
        } catch (e: IllegalArgumentException) {
            false
        }
    }

    /** Foreground service types whose runtime permissions are granted. */
    private fun foregroundTypes(): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return 0
        var types = 0
        if (granted(Manifest.permission.ACCESS_FINE_LOCATION) ||
            granted(Manifest.permission.ACCESS_COARSE_LOCATION)
        ) {
            types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            granted(Manifest.permission.RECORD_AUDIO)
        ) {
            types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        }
        return types
    }

    private fun granted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    /** Rebuilds the notification from [latestSnapshot]. */
    fun render() {
        if (!inForeground) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        try {
            manager.notify(NOTIFICATION_ID, buildNotification())
        } catch (e: SecurityException) {
            // Notifications are not allowed: the service keeps running silently.
        }
    }

    /** Removes the notification and stops the service. */
    fun shutDown() {
        removeNotification()
        stopSelf()
    }

    private fun removeNotification() {
        if (inForeground) {
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
            inForeground = false
        }
        (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)?.cancel(NOTIFICATION_ID)
    }

    private fun ensureChannel() {
        val channel = NotificationChannelCompat.Builder(CHANNEL_ID, NotificationManagerCompat.IMPORTANCE_LOW)
            .setName(CHANNEL_NAME)
            .setSound(null, null)
            .setVibrationEnabled(false)
            .setLightsEnabled(false)
            .setShowBadge(false)
            .build()
        NotificationManagerCompat.from(this).createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val text = WalkNotificationText.from(latestSnapshot)
        val crimson = ContextCompat.getColor(this, R.color.walk_notification_crimson_pulse)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_asf)
            .setContentTitle(CHANNEL_NAME)
            .setContentText("${text.statusLabel}  ${text.time}  ${text.leq}")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setColor(crimson)
            .setColorized(true)
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(views(R.layout.walk_notification_collapsed, text, expanded = false))
            .setCustomBigContentView(views(R.layout.walk_notification_expanded, text, expanded = true))
            .setContentIntent(openIntent())
            .build()
    }

    private fun views(layout: Int, text: WalkNotificationText, expanded: Boolean): RemoteViews {
        val views = RemoteViews(packageName, layout)
        views.setTextViewText(R.id.walk_status, text.statusLabel)
        views.setInt(R.id.walk_led, "setColorFilter", color(ledColorRes(text.led)))
        views.setTextViewText(R.id.walk_time, text.time)
        views.setTextViewText(R.id.walk_leq, text.leq)
        views.setTextColor(R.id.walk_leq, color(bandColorRes(text.leqBand)))
        views.setTextViewText(R.id.walk_now, text.now)
        if (expanded) {
            views.setTextViewText(R.id.walk_saved, text.saved)
            views.setTextViewText(R.id.walk_rejected, text.rejected)
            views.setTextViewText(R.id.walk_key_toggle, text.toggleLabel)
            views.setOnClickPendingIntent(R.id.walk_key_toggle, keyIntent(text.toggleAction))
            views.setOnClickPendingIntent(R.id.walk_key_stop, keyIntent(WalkNotificationActions.STOP))
        }
        return views
    }

    private fun color(res: Int): Int = ContextCompat.getColor(this, res)

    private fun ledColorRes(led: LedColor): Int = when (led) {
        LedColor.EMERALD -> R.color.walk_notification_phosphor_emerald
        LedColor.AMBER -> R.color.walk_notification_amber_peak
        LedColor.CRIMSON -> R.color.walk_notification_crimson_pulse
    }

    private fun bandColorRes(band: LeqBand): Int = when (band) {
        LeqBand.NONE -> R.color.walk_notification_text_muted
        LeqBand.GREEN -> R.color.walk_notification_phosphor_emerald
        LeqBand.YELLOW -> R.color.walk_notification_band_yellow
        LeqBand.ORANGE -> R.color.walk_notification_band_orange
        LeqBand.RED -> R.color.walk_notification_crimson_pulse
    }

    private fun keyIntent(action: String): PendingIntent {
        val intent = Intent(this, WalkNotificationService::class.java)
            .setAction(ACTION_KEY)
            .putExtra(EXTRA_KEY, action)
        return PendingIntent.getService(
            this,
            requestCodeFor(action),
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun openIntent(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
            .setAction(ACTION_OPEN)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            this,
            REQUEST_OPEN,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    companion object {
        const val CHANNEL_ID = "walk_recording"
        const val CHANNEL_NAME = "Walk recording"
        const val NOTIFICATION_ID = 0x0A5F
        const val ACTION_START = "com.rouxxel.asf.walknotification.START"
        const val ACTION_KEY = "com.rouxxel.asf.walknotification.KEY"
        const val ACTION_OPEN = "com.rouxxel.asf.walknotification.OPEN"
        const val EXTRA_KEY = "key"
        private const val REQUEST_OPEN = 10
        private const val START_TIMEOUT_MS = 3000L

        private val main = Handler(Looper.getMainLooper())
        private var instance: WalkNotificationService? = null
        private var pendingStart: ((Boolean) -> Unit)? = null
        private val startTimeout = Runnable {
            val callback = pendingStart
            pendingStart = null
            callback?.invoke(false)
        }

        /** Latest snapshot from Dart; rendered on start and update. */
        var latestSnapshot: WalkSnapshot = WalkSnapshot.EMPTY
            private set

        private fun requestCodeFor(action: String): Int = when (action) {
            WalkNotificationActions.PAUSE -> 1
            WalkNotificationActions.RESUME -> 2
            WalkNotificationActions.STOP -> 3
            else -> 4
        }

        /**
         * Starts the service in the foreground with [snapshot]. [onResult] receives
         * false when the service could not start or enter the foreground.
         */
        fun start(context: Context, snapshot: WalkSnapshot, onResult: (Boolean) -> Unit) {
            latestSnapshot = snapshot
            val running = instance
            if (running != null && running.inForeground) {
                running.render()
                onResult(true)
                return
            }
            pendingStart?.invoke(false)
            pendingStart = onResult
            main.removeCallbacks(startTimeout)
            try {
                val intent = Intent(context, WalkNotificationService::class.java).setAction(ACTION_START)
                // A plain start: the walk is started in-app, so the app is in the
                // foreground and the service promotes itself right away.
                if (context.startService(intent) == null) throw IllegalStateException("service not found")
            } catch (e: Exception) {
                pendingStart = null
                onResult(false)
                return
            }
            main.postDelayed(startTimeout, START_TIMEOUT_MS)
        }

        /** Replaces the shown values; ignored when the service is not running. */
        fun update(snapshot: WalkSnapshot) {
            latestSnapshot = snapshot
            instance?.render()
        }

        /** Removes the notification and stops the service. Safe to call twice. */
        fun stop(context: Context) {
            main.removeCallbacks(startTimeout)
            val callback = pendingStart
            pendingStart = null
            callback?.invoke(false)
            instance?.shutDown()
            try {
                context.stopService(Intent(context, WalkNotificationService::class.java))
            } catch (e: Exception) {
                // Nothing to stop.
            }
        }
    }
}
