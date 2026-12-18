package com.grandstrategy.imperium

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * One small channel for the save slot: the app asks where its private files
 * directory is and writes the campaign there. A channel rather than a plugin so
 * the build stays free of native dependencies.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "imperium/storage")
            .setMethodCallHandler { call, result ->
                if (call.method == "filesDir") {
                    result.success(filesDir.absolutePath)
                } else {
                    result.notImplemented()
                }
            }
    }
}
