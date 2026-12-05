package com.rouxxel.asf.ar

/**
 * Pure helpers for turning depth and camera image samples into points.
 * No Android or ARCore dependencies.
 */
object DepthProjector {
    /** Depth readings are millimetres in the low 13 bits of a DEPTH16 sample. */
    fun depthMillimetres(sample: Short): Int = sample.toInt() and 0x1FFF

    /**
     * Back-projects an image pixel with depth into ARCore camera space
     * (OpenGL convention: +X right, +Y up, -Z forward).
     *
     * @param px pixel column in the intrinsics' image space.
     * @param py pixel row in the intrinsics' image space (origin top-left).
     * @param depthMm distance along the optical axis in millimetres.
     * @param out receives x, y, z in metres.
     */
    fun toCameraSpace(
        px: Float, py: Float, depthMm: Int,
        fx: Float, fy: Float, cx: Float, cy: Float,
        out: FloatArray,
    ) {
        val z = depthMm / 1000f
        out[0] = (px - cx) * z / fx
        out[1] = -(py - cy) * z / fy
        out[2] = -z
    }

    /** Converts a BT.601 full-range YUV sample to packed 0xRRGGBB. */
    fun yuvToRgb(y: Int, u: Int, v: Int): Int {
        val uu = u - 128
        val vv = v - 128
        val r = clamp(y + (1.402f * vv).toInt())
        val g = clamp(y - (0.344136f * uu + 0.714136f * vv).toInt())
        val b = clamp(y + (1.772f * uu).toInt())
        return (r shl 16) or (g shl 8) or b
    }

    private fun clamp(v: Int): Int = if (v < 0) 0 else if (v > 255) 255 else v
}