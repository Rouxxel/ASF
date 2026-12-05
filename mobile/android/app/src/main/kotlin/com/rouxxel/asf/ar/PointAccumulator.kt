package com.rouxxel.asf.ar

/**
 * Bounded accumulator for a coloured point cloud.
 *
 * Holds at most [capacity] points. When full, every second stored point is dropped
 * and the admission stride doubles, so memory stays bounded and the kept points stay
 * spread over the whole scan rather than only the first or last seconds.
 *
 * Pure Kotlin. Not thread safe: use from one thread, or hand over after a join.
 */
class PointAccumulator(val capacity: Int) {
    init {
        require(capacity > 0) { "capacity must be positive" }
    }

    private var positions = FloatArray(INITIAL_POINTS * 3)
    private var colors = ByteArray(INITIAL_POINTS * 3)
    private var count = 0
    private var seen = 0L

    /** Current admission stride: one in every [stride] offered points is stored. */
    var stride: Int = 1
        private set

    /** Number of points currently stored. */
    val size: Int get() = count

    /** Offers a point. Non-finite points are ignored. Colors are 0..255. */
    fun add(x: Float, y: Float, z: Float, r: Int, g: Int, b: Int) {
        if (!x.isFinite() || !y.isFinite() || !z.isFinite()) return
        val n = seen++
        if (n % stride != 0L) return
        if (count == capacity) {
            decimate()
            // After decimation the stride doubled; re-check admission for this point.
            if (n % stride != 0L) return
        }
        if (count * 3 == positions.size) grow()
        val i = count * 3
        positions[i] = x
        positions[i + 1] = y
        positions[i + 2] = z
        colors[i] = r.toByte()
        colors[i + 1] = g.toByte()
        colors[i + 2] = b.toByte()
        count++
    }

    /** Copies the stored points as (positions, colors) arrays of exact size. */
    fun snapshot(): Pair<FloatArray, ByteArray> =
        Pair(positions.copyOf(count * 3), colors.copyOf(count * 3))

    private fun grow() {
        val newPoints = minOf(capacity.toLong(), (positions.size / 3) * 2L).toInt()
        positions = positions.copyOf(newPoints * 3)
        colors = colors.copyOf(newPoints * 3)
    }

    private fun decimate() {
        var out = 0
        var i = 0
        while (i < count) {
            if (i != out) {
                for (k in 0 until 3) {
                    positions[out * 3 + k] = positions[i * 3 + k]
                    colors[out * 3 + k] = colors[i * 3 + k]
                }
            }
            out++
            i += 2
        }
        count = out
        stride *= 2
    }

    private companion object {
        const val INITIAL_POINTS = 4096
    }
}