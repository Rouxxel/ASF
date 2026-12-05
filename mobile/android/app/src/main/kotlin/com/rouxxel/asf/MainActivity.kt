package com.rouxxel.asf

import com.rouxxel.asf.ar.ArChannelHandler
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var arHandler: ArChannelHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val handler = ArChannelHandler(applicationContext)
        handler.register(flutterEngine.dartExecutor.binaryMessenger)
        arHandler = handler
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        arHandler?.dispose()
        arHandler = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}