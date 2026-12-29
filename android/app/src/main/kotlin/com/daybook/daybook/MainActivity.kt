package com.daybook.daybook

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.daybook.daybook.alarm.AlarmPlatformChannel
import com.daybook.daybook.automation.AutomationPlatformChannel

class MainActivity : FlutterActivity() {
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
    }
}
