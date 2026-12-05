package com.rouxxel.asf.ar

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Serialises a coloured point cloud into a binary glTF 2.0 (GLB) container.
 *
 * Layout: 12-byte header, JSON chunk, BIN chunk. The BIN chunk holds all POSITION
 * data (VEC3 float) followed by all COLOR_0 data (VEC4 normalized unsigned byte,
 * alpha fixed at 255, so every element is 4-byte aligned). The scene has one node
 * that references one mesh with one primitive in POINTS mode.
 *
 * Pure Kotlin: no Android or ARCore dependencies.
 */
object GlbWriter {
    /** Maximum size of the produced file in bytes. */
    const val MAX_BYTES: Int = 30_000_000

    private const val MAGIC = 0x46546C67
    private const val VERSION = 2
    private const val CHUNK_JSON = 0x4E4F534A
    private const val CHUNK_BIN = 0x004E4942
    private const val BYTES_PER_POINT = 12 + 4
    private const val HEADER_BYTES = 12
    private const val CHUNK_HEADER_BYTES = 8

    // Upper bound for the JSON chunk (it is a few hundred bytes in practice).
    private const val JSON_RESERVE = 2048

    /**
     * @param positions x,y,z triples in metres; size must be a multiple of 3.
     * @param colors r,g,b triples as unsigned bytes; must hold one triple per point.
     * @param maxBytes size cap; points are uniformly subsampled to fit.
     * @return the GLB file bytes.
     */
    fun write(positions: FloatArray, colors: ByteArray, maxBytes: Int = MAX_BYTES): ByteArray {
        require(positions.size % 3 == 0) { "positions size must be a multiple of 3" }
        val total = positions.size / 3
        require(colors.size == total * 3) { "colors must hold 3 bytes per point" }
        require(total > 0) { "at least one point is required" }
        require(positions.all { it.isFinite() }) { "positions must be finite" }
        val maxPoints = (maxBytes - HEADER_BYTES - 2 * CHUNK_HEADER_BYTES - JSON_RESERVE) / BYTES_PER_POINT
        require(maxPoints > 0) { "maxBytes too small" }
        val count = minOf(total, maxPoints)

        val pos = ByteBuffer.allocate(count * 12).order(ByteOrder.LITTLE_ENDIAN)
        val col = ByteArray(count * 4)
        val min = floatArrayOf(Float.MAX_VALUE, Float.MAX_VALUE, Float.MAX_VALUE)
        val max = floatArrayOf(-Float.MAX_VALUE, -Float.MAX_VALUE, -Float.MAX_VALUE)
        for (i in 0 until count) {
            // Evenly spaced source index; keeps first point, spans the whole cloud.
            val src = if (count == total) i else (i.toLong() * total / count).toInt()
            for (k in 0 until 3) {
                val v = positions[src * 3 + k]
                pos.putFloat(v)
                if (v < min[k]) min[k] = v
                if (v > max[k]) max[k] = v
                col[i * 4 + k] = colors[src * 3 + k]
            }
            col[i * 4 + 3] = 0xFF.toByte()
        }

        val binLength = count * BYTES_PER_POINT
        val json = buildJson(count, min, max, binLength).toByteArray(Charsets.UTF_8)
        val jsonPadded = pad4(json.size)
        val binPadded = pad4(binLength)
        val totalLength = HEADER_BYTES + CHUNK_HEADER_BYTES + jsonPadded + CHUNK_HEADER_BYTES + binPadded

        val out = ByteBuffer.allocate(totalLength).order(ByteOrder.LITTLE_ENDIAN)
        out.putInt(MAGIC).putInt(VERSION).putInt(totalLength)
        out.putInt(jsonPadded).putInt(CHUNK_JSON).put(json)
        repeat(jsonPadded - json.size) { out.put(0x20) }
        out.putInt(binPadded).putInt(CHUNK_BIN).put(pos.array()).put(col)
        repeat(binPadded - binLength) { out.put(0) }
        return out.array()
    }

    private fun pad4(n: Int): Int = (n + 3) and 3.inv()

    private fun buildJson(count: Int, min: FloatArray, max: FloatArray, binLength: Int): String {
        val posBytes = count * 12
        val colBytes = count * 4
        return """{"asset":{"version":"2.0","generator":"ASF GlbWriter"},""" +
            """"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"mesh":0}],""" +
            """"meshes":[{"primitives":[{"attributes":{"POSITION":0,"COLOR_0":1},"mode":0}]}],""" +
            """"accessors":[""" +
            """{"bufferView":0,"componentType":5126,"count":$count,"type":"VEC3",""" +
            """"min":[${min.joinToString(",")}],"max":[${max.joinToString(",")}]},""" +
            """{"bufferView":1,"componentType":5121,"normalized":true,"count":$count,"type":"VEC4"}],""" +
            """"bufferViews":[""" +
            """{"buffer":0,"byteOffset":0,"byteLength":$posBytes,"target":34962},""" +
            """{"buffer":0,"byteOffset":$posBytes,"byteLength":$colBytes,"target":34962}],""" +
            """"buffers":[{"byteLength":$binLength}]}"""
    }
}