package com.rouxxel.asf.walknotification

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WalkNotificationModelTest {

    @Test
    fun parsesFullSnapshot() {
        val snapshot = WalkSnapshot.fromMap(
            mapOf(
                "status" to "paused",
                "elapsedMs" to 61_500,
                "leqDb" to 52.34,
                "nowDb" to 48.0,
                "saved" to 12,
                "rejected" to 3L,
            ),
        )
        assertEquals(WalkStatus.PAUSED, snapshot.status)
        assertEquals(61_500L, snapshot.elapsedMs)
        assertEquals(52.34, snapshot.leqDb!!, 1e-9)
        assertEquals(48.0, snapshot.nowDb!!, 1e-9)
        assertEquals(12, snapshot.saved)
        assertEquals(3, snapshot.rejected)
    }

    @Test
    fun nullOrEmptyMapUsesDefaults() {
        assertEquals(WalkSnapshot.EMPTY, WalkSnapshot.fromMap(null))
        val empty = WalkSnapshot.fromMap(emptyMap<String, Any?>())
        assertEquals(WalkStatus.RUNNING, empty.status)
        assertEquals(0L, empty.elapsedMs)
        assertNull(empty.leqDb)
        assertNull(empty.nowDb)
        assertEquals(0, empty.saved)
        assertEquals(0, empty.rejected)
    }

    @Test
    fun nullNanAndInfiniteDbBecomeNull() {
        val nulls = WalkSnapshot.fromMap(mapOf("leqDb" to null, "nowDb" to null))
        assertNull(nulls.leqDb)
        assertNull(nulls.nowDb)
        val nan = WalkSnapshot.fromMap(mapOf("leqDb" to Double.NaN, "nowDb" to Double.NEGATIVE_INFINITY))
        assertNull(nan.leqDb)
        assertNull(nan.nowDb)
        val inf = WalkSnapshot.fromMap(mapOf("leqDb" to Double.POSITIVE_INFINITY))
        assertNull(inf.leqDb)
    }

    @Test
    fun malformedFieldsFallBack() {
        val snapshot = WalkSnapshot.fromMap(
            mapOf(
                "status" to "flying",
                "elapsedMs" to "soon",
                "leqDb" to "loud",
                "saved" to -4,
                "rejected" to null,
            ),
        )
        assertEquals(WalkStatus.RUNNING, snapshot.status)
        assertEquals(0L, snapshot.elapsedMs)
        assertNull(snapshot.leqDb)
        assertEquals(0, snapshot.saved)
        assertEquals(0, snapshot.rejected)
        assertEquals(0L, WalkSnapshot.fromMap(mapOf("elapsedMs" to -500)).elapsedMs)
    }

    @Test
    fun integerDbIsAccepted() {
        assertEquals(60.0, WalkSnapshot.fromMap(mapOf("leqDb" to 60)).leqDb!!, 1e-9)
    }

    @Test
    fun parsesEveryStatus() {
        assertEquals(WalkStatus.RUNNING, WalkStatus.fromWire("running"))
        assertEquals(WalkStatus.PAUSED, WalkStatus.fromWire("paused"))
        assertEquals(WalkStatus.PAUSED_VEHICLE, WalkStatus.fromWire("pausedVehicle"))
        assertEquals(WalkStatus.PAUSED_LOW_BATTERY, WalkStatus.fromWire("pausedLowBattery"))
        assertEquals(WalkStatus.RUNNING, WalkStatus.fromWire(null))
        assertFalse(WalkStatus.RUNNING.isPaused)
        assertTrue(WalkStatus.PAUSED_VEHICLE.isPaused)
    }

    @Test
    fun formatsElapsedTime() {
        assertEquals("00:00:00", WalkNotificationFormat.elapsed(0))
        assertEquals("00:00:00", WalkNotificationFormat.elapsed(999))
        assertEquals("00:00:59", WalkNotificationFormat.elapsed(59_000))
        assertEquals("00:00:59", WalkNotificationFormat.elapsed(59_999))
        assertEquals("00:01:00", WalkNotificationFormat.elapsed(60_000))
        assertEquals("01:00:00", WalkNotificationFormat.elapsed(3_600_000))
        assertEquals("01:02:03", WalkNotificationFormat.elapsed(3_723_000))
        assertEquals("100:00:00", WalkNotificationFormat.elapsed(360_000_000))
        assertEquals("00:00:00", WalkNotificationFormat.elapsed(-5_000))
    }

    @Test
    fun formatsDb() {
        assertEquals("52.3", WalkNotificationFormat.db(52.34))
        assertEquals("52.4", WalkNotificationFormat.db(52.36))
        assertEquals("0.0", WalkNotificationFormat.db(0.0))
        assertEquals("100.0", WalkNotificationFormat.db(100.0))
        assertEquals("--", WalkNotificationFormat.db(null))
        assertEquals("--", WalkNotificationFormat.db(Double.NaN))
        assertEquals("--", WalkNotificationFormat.db(Double.NEGATIVE_INFINITY))
    }

    @Test
    fun statusLabels() {
        assertEquals("REC", WalkNotificationFormat.statusLabel(WalkStatus.RUNNING))
        assertEquals("PAUSED", WalkNotificationFormat.statusLabel(WalkStatus.PAUSED))
        assertEquals("VEHICLE", WalkNotificationFormat.statusLabel(WalkStatus.PAUSED_VEHICLE))
        assertEquals("LOW BATT", WalkNotificationFormat.statusLabel(WalkStatus.PAUSED_LOW_BATTERY))
    }

    @Test
    fun ledColors() {
        assertEquals(LedColor.EMERALD, WalkNotificationFormat.ledColor(WalkStatus.RUNNING))
        assertEquals(LedColor.AMBER, WalkNotificationFormat.ledColor(WalkStatus.PAUSED))
        assertEquals(LedColor.AMBER, WalkNotificationFormat.ledColor(WalkStatus.PAUSED_VEHICLE))
        assertEquals(LedColor.CRIMSON, WalkNotificationFormat.ledColor(WalkStatus.PAUSED_LOW_BATTERY))
    }

    @Test
    fun keyLabelsFollowStatus() {
        assertEquals("PAUSE", WalkNotificationFormat.toggleLabel(WalkStatus.RUNNING))
        assertEquals("pause", WalkNotificationFormat.toggleAction(WalkStatus.RUNNING))
        for (status in listOf(WalkStatus.PAUSED, WalkStatus.PAUSED_VEHICLE, WalkStatus.PAUSED_LOW_BATTERY)) {
            assertEquals("RESUME", WalkNotificationFormat.toggleLabel(status))
            assertEquals("resume", WalkNotificationFormat.toggleAction(status))
        }
    }

    @Test
    fun leqBandThresholdsMatchDbColorScale() {
        assertEquals(LeqBand.NONE, WalkNotificationFormat.band(null))
        assertEquals(LeqBand.NONE, WalkNotificationFormat.band(Double.NaN))
        assertEquals(LeqBand.GREEN, WalkNotificationFormat.band(0.0))
        assertEquals(LeqBand.GREEN, WalkNotificationFormat.band(44.99))
        assertEquals(LeqBand.YELLOW, WalkNotificationFormat.band(45.0))
        assertEquals(LeqBand.YELLOW, WalkNotificationFormat.band(64.99))
        assertEquals(LeqBand.ORANGE, WalkNotificationFormat.band(65.0))
        assertEquals(LeqBand.ORANGE, WalkNotificationFormat.band(79.99))
        assertEquals(LeqBand.RED, WalkNotificationFormat.band(80.0))
        assertEquals(LeqBand.RED, WalkNotificationFormat.band(120.0))
    }

    @Test
    fun buildsNotificationTexts() {
        val text = WalkNotificationText.from(
            WalkSnapshot(
                status = WalkStatus.RUNNING,
                elapsedMs = 3_723_000,
                leqDb = 66.04,
                nowDb = null,
                saved = 7,
                rejected = 2,
            ),
        )
        assertEquals("REC", text.statusLabel)
        assertEquals(LedColor.EMERALD, text.led)
        assertEquals("TIME 01:02:03", text.time)
        assertEquals("LEQ 66.0 dB", text.leq)
        assertEquals(LeqBand.ORANGE, text.leqBand)
        assertEquals("NOW -- dB", text.now)
        assertEquals("SAVED 7", text.saved)
        assertEquals("REJECTED 2", text.rejected)
        assertEquals("PAUSE", text.toggleLabel)
        assertEquals("pause", text.toggleAction)
    }
}
