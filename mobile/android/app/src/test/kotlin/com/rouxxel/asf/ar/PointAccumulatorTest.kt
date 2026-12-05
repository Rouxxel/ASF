package com.rouxxel.asf.ar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PointAccumulatorTest {
    @Test
    fun storesAllPointsBelowCapacity() {
        val acc = PointAccumulator(100)
        for (i in 0 until 50) acc.add(i.toFloat(), 0f, 0f, 1, 2, 3)
        assertEquals(50, acc.size)
        val (p, c) = acc.snapshot()
        assertEquals(150, p.size)
        assertEquals(49f, p[49 * 3], 0f)
        assertEquals(3, c[2].toInt())
    }

    @Test
    fun ignoresNonFinitePoints() {
        val acc = PointAccumulator(10)
        acc.add(Float.NaN, 0f, 0f, 0, 0, 0)
        acc.add(0f, Float.POSITIVE_INFINITY, 0f, 0, 0, 0)
        assertEquals(0, acc.size)
    }

    @Test
    fun staysBoundedAndSpansWholeScan() {
        val acc = PointAccumulator(1000)
        for (i in 0 until 100_000) acc.add(i.toFloat(), 0f, 0f, 255, 255, 255)
        assertTrue(acc.size <= 1000)
        assertTrue(acc.size > 400)
        val (p, _) = acc.snapshot()
        assertEquals(0f, p[0], 0f)
        assertTrue(p[(acc.size - 1) * 3] > 90_000f)
    }

    @Test
    fun snapshotColorsMatchPositions() {
        val acc = PointAccumulator(8)
        for (i in 0 until 40) acc.add(i.toFloat(), 0f, 0f, i, 0, 0)
        val (p, c) = acc.snapshot()
        for (i in 0 until acc.size) assertEquals(p[i * 3].toInt(), c[i * 3].toInt())
    }
}