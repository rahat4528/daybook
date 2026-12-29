package com.daybook.daybook

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.daybook.daybook.alarm.AlarmPlatformChannel
import com.daybook.daybook.automation.AutomationPlatformChannel

class MainActivity : FlutterActivity() {
    companion object {
        const val WINDOW_SECURITY_CHANNEL = "com.daybook.daybook/window_security"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AlarmPlatformChannel.CHANNEL_NAME
        ).setMethodCallHandler(AlarmPlatformChannel(this))

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AutomationPlatformChannel.CHANNEL_NAME
        ).setMethodCallHandler(AutomationPlatformChannel(this))

        // Part 21 Vault: Toggle Android FLAG_SECURE to block screenshots & recents preview.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WINDOW_SECURITY_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecureWindow" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
