package com.rouxxel.asf.ar

import org.junit.Assert.assertEquals
import org.junit.Test

class DepthProjectorTest {
    @Test
    fun principalPointProjectsOnAxis() {
        val out = FloatArray(3)
        DepthProjector.toCameraSpace(320f, 240f, 2000, 500f, 500f, 320f, 240f, out)
        assertEquals(0f, out[0], 1e-6f)
        assertEquals(0f, out[1], 1e-6f)
        assertEquals(-2f, out[2], 1e-6f)
    }

    @Test
    fun rightAndDownPixelsMapToOpenGlAxes() {
        val out = FloatArray(3)
        DepthProjector.toCameraSpace(820f, 490f, 1000, 500f, 500f, 320f, 240f, out)
        assertEquals(1f, out[0], 1e-5f)
        assertEquals(-0.5f, out[1], 1e-5f)
        assertEquals(-1f, out[2], 1e-6f)
    }

    @Test
    fun depthMasksConfidenceBits() {
        assertEquals(1234, DepthProjector.depthMillimetres((0xE000 or 1234).toShort()))
    }

    @Test
    fun yuvGreyAndClamp() {
        assertEquals(0x808080, DepthProjector.yuvToRgb(128, 128, 128))
        assertEquals(0xFFFFFF, DepthProjector.yuvToRgb(255, 128, 128))
    }
}