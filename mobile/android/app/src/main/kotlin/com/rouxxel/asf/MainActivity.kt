package com.rouxxel.asf

import android.content.Intent
import android.os.Bundle
import com.rouxxel.asf.ar.ArChannelHandler
import com.rouxxel.asf.walknotification.WalkNotificationChannelHandler
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var arHandler: ArChannelHandler? = null
    private var walkNotificationHandler: WalkNotificationChannelHandler? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            WalkNotificationChannelHandler.handleLaunchIntent(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        WalkNotificationChannelHandler.handleLaunchIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val handler = ArChannelHandler(applicationContext)
        handler.register(messenger)
        arHandler = handler
        val walkHandler = WalkNotificationChannelHandler(applicationContext)
        walkHandler.register(messenger)
        walkNotificationHandler = walkHandler
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        arHandler?.dispose()
        arHandler = null
        walkNotificationHandler?.dispose()
        walkNotificationHandler = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}