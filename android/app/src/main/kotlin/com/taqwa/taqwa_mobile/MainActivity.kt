package com.taqwa.taqwa_mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        // Registers every plugin — must stay first.
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // «رجوع» pressed twice on a home screen (AppBackGuard):
                    // leave the way the home key does — the activity is not
                    // finished, so nothing is closed and nobody is signed out.
                    "moveToBackground" -> result.success(moveTaskToBack(true))
                    else -> result.notImplemented()
                }
            }
    }

    private companion object {
        const val CHANNEL = "com.taqwa.taqwa_mobile/app"
    }
}
