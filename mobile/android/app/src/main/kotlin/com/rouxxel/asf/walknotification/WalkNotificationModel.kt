package com.rouxxel.asf.walknotification

import java.util.Locale

/** Walk status as sent by Dart in the snapshot `status` field. */
enum class WalkStatus(val wire: String) {
    RUNNING("running"),
    PAUSED("paused"),
    PAUSED_VEHICLE("pausedVehicle"),
    PAUSED_LOW_BATTERY("pausedLowBattery");

    /** True for every paused variant. */
    val isPaused: Boolean get() = this != RUNNING

    companion object {
        /** Parses the wire value; unknown or missing values fall back to [RUNNING]. */
        fun fromWire(value: Any?): WalkStatus =
            entries.firstOrNull { it.wire == value } ?: RUNNING
    }
}

/**
 * dB band of a level, mirroring `DbColorScale` in
 * `mobile/lib/features/map/domain/db_color_scale.dart`. [NONE] means no value.
 */
enum class LeqBand { NONE, GREEN, YELLOW, ORANGE, RED }

/** Color slot of the status LED. */
enum class LedColor { EMERALD, AMBER, CRIMSON }

/** Immutable copy of the snapshot map sent over `asf/walk_notification`. */
data class WalkSnapshot(
    val status: WalkStatus = WalkStatus.RUNNING,
    val elapsedMs: Long = 0,
    val leqDb: Double? = null,
    val nowDb: Double? = null,
    val saved: Int = 0,
    val rejected: Int = 0,
) {
    companion object {
        val EMPTY = WalkSnapshot()

        /**
         * Parses a channel argument map. Missing, null or malformed fields use
         * defaults; non-finite dB values become null; negative counts and
         * durations are clamped to 0.
         */
        fun fromMap(map: Map<*, *>?): WalkSnapshot {
            if (map == null) return EMPTY
            return WalkSnapshot(
                status = WalkStatus.fromWire(map["status"]),
                elapsedMs = ((map["elapsedMs"] as? Number)?.toLong() ?: 0L).coerceAtLeast(0L),
                leqDb = finiteOrNull(map["leqDb"]),
                nowDb = finiteOrNull(map["nowDb"]),
                saved = count(map["saved"]),
                rejected = count(map["rejected"]),
            )
        }

        private fun finiteOrNull(value: Any?): Double? =
            (value as? Number)?.toDouble()?.takeIf { it.isFinite() }

        private fun count(value: Any?): Int =
            ((value as? Number)?.toLong() ?: 0L).coerceIn(0L, Int.MAX_VALUE.toLong()).toInt()
    }
}

/** Pure formatting helpers for the notification texts. */
object WalkNotificationFormat {
    /** Lower bound (inclusive) of the yellow band, as in `DbColorScale.yellowFrom`. */
    const val YELLOW_FROM = 45.0

    /** Lower bound (inclusive) of the orange band, as in `DbColorScale.orangeFrom`. */
    const val ORANGE_FROM = 65.0

    /** Lower bound (inclusive) of the red band, as in `DbColorScale.redFrom`. */
    const val RED_FROM = 80.0

    const val PLACEHOLDER = "--"

    /** Formats [elapsedMs] as `hh:mm:ss` (hours grow past two digits if needed). */
    fun elapsed(elapsedMs: Long): String {
        val totalSeconds = elapsedMs.coerceAtLeast(0L) / 1000L
        val h = totalSeconds / 3600L
        val m = (totalSeconds % 3600L) / 60L
        val s = totalSeconds % 60L
        return String.format(Locale.US, "%02d:%02d:%02d", h, m, s)
    }

    /** Formats [db] with one decimal, or `--` when null or non-finite. */
    fun db(db: Double?): String =
        if (db == null || !db.isFinite()) PLACEHOLDER else String.format(Locale.US, "%.1f", db)

    /** Short status label shown next to the LED. */
    fun statusLabel(status: WalkStatus): String = when (status) {
        WalkStatus.RUNNING -> "REC"
        WalkStatus.PAUSED -> "PAUSED"
        WalkStatus.PAUSED_VEHICLE -> "VEHICLE"
        WalkStatus.PAUSED_LOW_BATTERY -> "LOW BATT"
    }

    /** Status LED color. */
    fun ledColor(status: WalkStatus): LedColor = when (status) {
        WalkStatus.RUNNING -> LedColor.EMERALD
        WalkStatus.PAUSED, WalkStatus.PAUSED_VEHICLE -> LedColor.AMBER
        WalkStatus.PAUSED_LOW_BATTERY -> LedColor.CRIMSON
    }

    /** Label of the pause/resume key. */
    fun toggleLabel(status: WalkStatus): String = if (status.isPaused) "RESUME" else "PAUSE"

    /** Action event emitted by the pause/resume key. */
    fun toggleAction(status: WalkStatus): String =
        if (status.isPaused) WalkNotificationActions.RESUME else WalkNotificationActions.PAUSE

    /** Band for [db]; [LeqBand.NONE] when null or non-finite. */
    fun band(db: Double?): LeqBand = when {
        db == null || !db.isFinite() -> LeqBand.NONE
        db >= RED_FROM -> LeqBand.RED
        db >= ORANGE_FROM -> LeqBand.ORANGE
        db >= YELLOW_FROM -> LeqBand.YELLOW
        else -> LeqBand.GREEN
    }
}

/** All texts and color slots for one rendering of the notification. */
data class WalkNotificationText(
    val statusLabel: String,
    val led: LedColor,
    val time: String,
    val leq: String,
    val leqBand: LeqBand,
    val now: String,
    val saved: String,
    val rejected: String,
    val toggleLabel: String,
    val toggleAction: String,
) {
    companion object {
        fun from(snapshot: WalkSnapshot): WalkNotificationText = WalkNotificationText(
            statusLabel = WalkNotificationFormat.statusLabel(snapshot.status),
            led = WalkNotificationFormat.ledColor(snapshot.status),
            time = "TIME ${WalkNotificationFormat.elapsed(snapshot.elapsedMs)}",
            leq = "LEQ ${WalkNotificationFormat.db(snapshot.leqDb)} dB",
            leqBand = WalkNotificationFormat.band(snapshot.leqDb),
            now = "NOW ${WalkNotificationFormat.db(snapshot.nowDb)} dB",
            saved = "SAVED ${snapshot.saved}",
            rejected = "REJECTED ${snapshot.rejected}",
            toggleLabel = WalkNotificationFormat.toggleLabel(snapshot.status),
            toggleAction = WalkNotificationFormat.toggleAction(snapshot.status),
        )
    }
}
