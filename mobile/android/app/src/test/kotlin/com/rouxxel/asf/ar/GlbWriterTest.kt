package com.rouxxel.asf.ar

import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class GlbWriterTest {
    private fun cloud(n: Int): Pair<FloatArray, ByteArray> {
        val p = FloatArray(n * 3)
        val c = ByteArray(n * 3)
        for (i in 0 until n) {
            p[i * 3] = (i % 100) * 0.5f - 10f
            p[i * 3 + 1] = (i % 37) * 0.25f
            p[i * 3 + 2] = (i % 11) - 10f
            c[i * 3] = (i % 256).toByte()
        }
        return p to c
    }

    private fun json(glb: ByteArray): String {
        val b = ByteBuffer.wrap(glb).order(ByteOrder.LITTLE_ENDIAN)
        val len = b.getInt(12)
        return String(glb, 20, len, Charsets.UTF_8)
    }

    @Test
    fun headerAndChunksAreValid() {
        val (p, c) = cloud(10)
        val glb = GlbWriter.write(p, c)
        val b = ByteBuffer.wrap(glb).order(ByteOrder.LITTLE_ENDIAN)
        assertEquals(0x46546C67, b.getInt(0))
        assertEquals(2, b.getInt(4))
        assertEquals(glb.size, b.getInt(8))
        assertEquals(0, glb.size % 4)
        val jsonLen = b.getInt(12)
        assertEquals(0x4E4F534A, b.getInt(16))
        assertEquals(0, jsonLen % 4)
        val binOffset = 20 + jsonLen
        assertEquals(0x004E4942, b.getInt(binOffset + 4))
        assertEquals(glb.size, binOffset + 8 + b.getInt(binOffset))
        val j = json(glb)
        assertTrue(j.contains("\"mode\":0"))
        assertTrue(j.contains("\"COLOR_0\":1"))
        assertTrue(j.contains("\"POSITION\":0"))
    }

    @Test
    fun thousandPointsHaveCountAndBounds() {
        val (p, c) = cloud(1000)
        val j = json(GlbWriter.write(p, c))
        assertTrue(j.contains("\"count\":1000,\"type\":\"VEC3\""))
        assertTrue(j.contains("\"min\":[-10.0,0.0,-10.0]"))
        assertTrue(j.contains("\"max\":[39.5,9.0,0.0]"))
    }

    @Test
    fun positionsAndColorsAreStoredLittleEndian() {
        val glb = GlbWriter.write(floatArrayOf(1f, 2f, 3f), byteArrayOf(10, 20, 30))
        val b = ByteBuffer.wrap(glb).order(ByteOrder.LITTLE_ENDIAN)
        val bin = 20 + b.getInt(12) + 8
        assertEquals(1f, b.getFloat(bin), 0f)
        assertEquals(3f, b.getFloat(bin + 8), 0f)
        assertEquals(10, glb[bin + 12].toInt())
        assertEquals(30, glb[bin + 14].toInt())
        assertEquals(-1, glb[bin + 15].toInt())
    }

    @Test
    fun oversizedInputIsSubsampledUnderCap() {
        val n = 2_500_000 // 16 bytes each = 40 MB uncapped
        val (p, c) = cloud(n)
        val glb = GlbWriter.write(p, c)
        assertTrue(glb.size <= GlbWriter.MAX_BYTES)
        assertTrue(glb.size > GlbWriter.MAX_BYTES * 9 / 10)
        val count = Regex("\"count\":(\\d+),\"type\":\"VEC3\"").find(json(glb))!!.groupValues[1].toInt()
        assertTrue(count in 1 until n)
    }

    @Test(expected = IllegalArgumentException::class)
    fun emptyInputIsRejected() {
        GlbWriter.write(FloatArray(0), ByteArray(0))
    }
}