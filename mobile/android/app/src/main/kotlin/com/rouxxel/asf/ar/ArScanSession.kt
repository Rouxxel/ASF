package com.rouxxel.asf.ar

import android.content.Context
import android.media.Image
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.view.Surface
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Frame
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import java.io.File
import java.nio.ByteOrder
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Failure with a stable channel error code. */
class ArScanException(val code: String, message: String, cause: Throwable? = null) :
    Exception(message, cause)

/** Result of a finished scan. */
data class ArScanOutput(val glbPath: String, val sizeBytes: Long, val pointCount: Int)

/**
 * Headless ARCore capture: no AR view. The session renders its camera feed into an
 * external texture bound on a 1x1 pbuffer EGL context owned by the worker thread.
 *
 * Lifecycle: [start] (blocks until the camera is running or fails), then [stop],
 * which ends the loop, writes the GLB and releases all resources. [abort] releases
 * without writing.
 */
class ArScanSession(
    private val context: Context,
    private val onPose: (Map<String, Any>) -> Unit,
) {
    private val points = PointAccumulator(MAX_POINTS)
    private val seenFeatureIds = HashSet<Int>()

    @Volatile private var running = false
    @Volatile private var failure: ArScanException? = null
    private var worker: Thread? = null
    private var session: Session? = null
    private var depthEnabled = false

    // EGL state, touched only by the worker thread.
    private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
    private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE

    private var startNanos = 0L
    private var lastPose = floatArrayOf(0f, 0f, 0f)
    private var lastState = "PAUSED"

    /** Starts capture. Throws [ArScanException]. */
    fun start() {
        check(worker == null) { "already started" }
        val created = try {
            when (ArCoreApk.getInstance().checkAvailability(context)) {
                ArCoreApk.Availability.SUPPORTED_INSTALLED -> Session(context)
                else -> throw ArScanException("arcore_unavailable", "ARCore is not installed or not supported")
            }
        } catch (e: ArScanException) {
            throw e
        } catch (e: Exception) {
            throw ArScanException("session_failed", "Cannot create ARCore session: ${e.javaClass.simpleName}", e)
        }
        session = created
        try {
            val config = Config(created)
            config.updateMode = Config.UpdateMode.BLOCKING
            config.focusMode = Config.FocusMode.AUTO
            depthEnabled = created.isDepthModeSupported(Config.DepthMode.AUTOMATIC)
            config.depthMode = if (depthEnabled) Config.DepthMode.AUTOMATIC else Config.DepthMode.DISABLED
            created.configure(config)
        } catch (e: Exception) {
            release()
            throw ArScanException("session_failed", "Cannot configure ARCore session: ${e.javaClass.simpleName}", e)
        }

        val ready = CountDownLatch(1)
        var startError: ArScanException? = null
        running = true
        startNanos = System.nanoTime()
        val t = Thread({
            try {
                setUpGl()
                created.setCameraTextureName(createExternalTexture())
                created.setDisplayGeometry(Surface.ROTATION_0, DISPLAY_SIZE, DISPLAY_SIZE)
                created.resume()
            } catch (e: Exception) {
                startError = ArScanException("session_failed", "Cannot start camera: ${e.javaClass.simpleName}", e)
                running = false
            } finally {
                ready.countDown()
            }
            if (running) loop(created)
            try { created.pause() } catch (_: Exception) {}
            tearDownGl()
        }, "asf-ar-scan")
        worker = t
        t.start()
        if (!ready.await(START_TIMEOUT_S, TimeUnit.SECONDS) || startError != null) {
            running = false
            t.join(JOIN_TIMEOUT_MS)
            worker = null
            release()
            throw startError ?: ArScanException("session_failed", "Camera start timed out")
        }
    }

    /** Ends capture, writes the GLB under `<documents>/scans/` and releases ARCore. */
    fun stop(): ArScanOutput {
        running = false
        worker?.join(JOIN_TIMEOUT_MS)
        worker = null
        release()
        val (positions, colors) = points.snapshot()
        if (positions.isEmpty()) {
            throw failure ?: ArScanException("no_points", "No points were captured")
        }
        try {
            val bytes = GlbWriter.write(positions, colors)
            val dir = File(context.getDir("flutter", Context.MODE_PRIVATE), "scans")
            if (!dir.isDirectory && !dir.mkdirs()) {
                throw ArScanException("export_failed", "Cannot create scans directory")
            }
            val file = File(dir, "scan_${System.currentTimeMillis()}.glb")
            file.writeBytes(bytes)
            return ArScanOutput(file.absolutePath, bytes.size.toLong(), positions.size / 3)
        } catch (e: ArScanException) {
            throw e
        } catch (e: Exception) {
            throw ArScanException("export_failed", "Cannot write GLB: ${e.javaClass.simpleName}", e)
        }
    }

    /** Releases resources without writing a file. Safe to call repeatedly. */
    fun abort() {
        running = false
        worker?.join(JOIN_TIMEOUT_MS)
        worker = null
        release()
    }

    private fun release() {
        try { session?.close() } catch (_: Exception) {}
        session = null
    }

    private fun loop(s: Session) {
        var lastEmit = 0L
        var lastDepth = 0L
        while (running) {
            val frame: Frame = try {
                s.update()
            } catch (e: Exception) {
                failure = ArScanException("session_failed", "ARCore update failed: ${e.javaClass.simpleName}", e)
                running = false
                lastState = "STOPPED"
                emit()
                return
            }
            val camera = frame.camera
            lastState = camera.trackingState.name
            if (camera.trackingState == TrackingState.TRACKING) {
                val p = camera.pose
                lastPose = floatArrayOf(p.tx(), p.ty(), p.tz())
                collectFeaturePoints(frame)
                val now = System.nanoTime()
                if (depthEnabled && now - lastDepth >= DEPTH_INTERVAL_NS) {
                    lastDepth = now
                    collectDepthPoints(frame)
                }
            }
            val now = System.nanoTime()
            if (now - lastEmit >= EVENT_INTERVAL_NS) {
                lastEmit = now
                emit()
            }
        }
    }

    private fun emit() {
        onPose(
            mapOf(
                "offsetMs" to (System.nanoTime() - startNanos) / 1_000_000L,
                "x" to lastPose[0].toDouble(),
                "y" to lastPose[1].toDouble(),
                "z" to lastPose[2].toDouble(),
                "trackingState" to lastState,
                "pointCount" to points.size,
            ),
        )
    }

    private fun collectFeaturePoints(frame: Frame) {
        try {
            frame.acquirePointCloud().use { cloud ->
                val buf = cloud.points
                val ids = cloud.ids
                val n = buf.remaining() / 4
                for (i in 0 until n) {
                    val confidence = buf.get(i * 4 + 3)
                    if (confidence < MIN_CONFIDENCE) continue
                    if (ids != null && ids.limit() > i && !seenFeatureIds.add(ids.get(i))) continue
                    points.add(buf.get(i * 4), buf.get(i * 4 + 1), buf.get(i * 4 + 2), 255, 255, 255)
                }
            }
        } catch (_: Exception) {
            // Feature points are best effort for this frame.
        }
    }

    /** Samples the 16-bit depth image on a grid, colouring from the CPU camera image. */
    private fun collectDepthPoints(frame: Frame) {
        var depth: Image? = null
        var cam: Image? = null
        try {
            depth = frame.acquireDepthImage16Bits()
            cam = try { frame.acquireCameraImage() } catch (_: Exception) { null }
            val intr = frame.camera.imageIntrinsics
            val pose = frame.camera.pose
            val dw = depth.width
            val dh = depth.height
            val plane = depth.planes[0]
            val buf = plane.buffer.order(ByteOrder.nativeOrder()).asShortBuffer()
            val rowShorts = plane.rowStride / 2
            val pixShorts = plane.pixelStride / 2
            val iw = intr.imageDimensions[0].toFloat()
            val ih = intr.imageDimensions[1].toFloat()
            val fx = intr.focalLength[0]
            val fy = intr.focalLength[1]
            val cx = intr.principalPoint[0]
            val cy = intr.principalPoint[1]
            val cam3 = FloatArray(3)
            var y = 0
            while (y < dh) {
                var x = 0
                while (x < dw) {
                    val mm = DepthProjector.depthMillimetres(buf.get(y * rowShorts + x * pixShorts))
                    if (mm in MIN_DEPTH_MM..MAX_DEPTH_MM) {
                        // Map the depth pixel to the CPU image the intrinsics describe.
                        val px = (x + 0.5f) * iw / dw
                        val py = (y + 0.5f) * ih / dh
                        DepthProjector.toCameraSpace(px, py, mm, fx, fy, cx, cy, cam3)
                        val w = pose.transformPoint(cam3)
                        val rgb = if (cam != null) sampleColor(cam, px, py, iw, ih) else 0xFFFFFF
                        points.add(w[0], w[1], w[2], (rgb shr 16) and 0xFF, (rgb shr 8) and 0xFF, rgb and 0xFF)
                    }
                    x += DEPTH_STEP
                }
                y += DEPTH_STEP
            }
        } catch (_: Exception) {
            // Depth not yet available or image released early: skip this sample.
        } finally {
            try { depth?.close() } catch (_: Exception) {}
            try { cam?.close() } catch (_: Exception) {}
        }
    }

    private fun sampleColor(img: Image, px: Float, py: Float, iw: Float, ih: Float): Int {
        return try {
            val x = (px * img.width / iw).toInt().coerceIn(0, img.width - 1)
            val y = (py * img.height / ih).toInt().coerceIn(0, img.height - 1)
            val yp = img.planes[0]
            val up = img.planes[1]
            val vp = img.planes[2]
            val yv = yp.buffer.get(y * yp.rowStride + x * yp.pixelStride).toInt() and 0xFF
            val cxp = x / 2
            val cyp = y / 2
            val u = up.buffer.get(cyp * up.rowStride + cxp * up.pixelStride).toInt() and 0xFF
            val v = vp.buffer.get(cyp * vp.rowStride + cxp * vp.pixelStride).toInt() and 0xFF
            DepthProjector.yuvToRgb(yv, u, v)
        } catch (_: Exception) {
            0xFFFFFF
        }
    }

    private fun setUpGl() {
        eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        check(eglDisplay != EGL14.EGL_NO_DISPLAY) { "no EGL display" }
        val version = IntArray(2)
        check(EGL14.eglInitialize(eglDisplay, version, 0, version, 1)) { "eglInitialize failed" }
        val attribs = intArrayOf(
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
            EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8,
            EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val num = IntArray(1)
        check(EGL14.eglChooseConfig(eglDisplay, attribs, 0, configs, 0, 1, num, 0) && num[0] > 0) {
            "no EGL config"
        }
        eglContext = EGL14.eglCreateContext(
            eglDisplay, configs[0], EGL14.EGL_NO_CONTEXT,
            intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0,
        )
        check(eglContext != EGL14.EGL_NO_CONTEXT) { "eglCreateContext failed" }
        eglSurface = EGL14.eglCreatePbufferSurface(
            eglDisplay, configs[0],
            intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0,
        )
        check(eglSurface != EGL14.EGL_NO_SURFACE) { "eglCreatePbufferSurface failed" }
        check(EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) { "eglMakeCurrent failed" }
    }

    private fun createExternalTexture(): Int {
        val tex = IntArray(1)
        GLES20.glGenTextures(1, tex, 0)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, tex[0])
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        return tex[0]
    }

    private fun tearDownGl() {
        if (eglDisplay == EGL14.EGL_NO_DISPLAY) return
        EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
        if (eglSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(eglDisplay, eglSurface)
        if (eglContext != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(eglDisplay, eglContext)
        EGL14.eglTerminate(eglDisplay)
        eglDisplay = EGL14.EGL_NO_DISPLAY
        eglSurface = EGL14.EGL_NO_SURFACE
        eglContext = EGL14.EGL_NO_CONTEXT
    }

    companion object {
        /** 1,000,000 points are 16 MB in the GLB, safely under the 30 MB cap. */
        const val MAX_POINTS = 1_000_000
        private const val DISPLAY_SIZE = 640
        private const val START_TIMEOUT_S = 10L
        private const val JOIN_TIMEOUT_MS = 5_000L
        private const val EVENT_INTERVAL_NS = 500_000_000L
        private const val DEPTH_INTERVAL_NS = 200_000_000L
        private const val DEPTH_STEP = 3
        private const val MIN_DEPTH_MM = 200
        private const val MAX_DEPTH_MM = 5_000
        private const val MIN_CONFIDENCE = 0.1f

        /** `{arcore, depth}` for the device. Never throws. */
        fun probe(context: Context): Pair<Boolean, Boolean> {
            return try {
                if (ArCoreApk.getInstance().checkAvailability(context) !=
                    ArCoreApk.Availability.SUPPORTED_INSTALLED
                ) {
                    return Pair(false, false)
                }
                val s = Session(context)
                try {
                    Pair(true, s.isDepthModeSupported(Config.DepthMode.AUTOMATIC))
                } finally {
                    s.close()
                }
            } catch (_: Throwable) {
                Pair(false, false)
            }
        }
    }
}