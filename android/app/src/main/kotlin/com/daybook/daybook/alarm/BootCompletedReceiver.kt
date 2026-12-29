package com.daybook.daybook.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.daybook.daybook.automation.AutomationPlatformChannel

class BootCompletedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_LOCKED_BOOT_COMPLETED ||
            action == Intent.ACTION_TIME_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED) {

            // Part 16: Re-register persisted INEXACT mode & rule schedules on boot/clock/timezone change.
            // Direct Boot (`ACTION_LOCKED_BOOT_COMPLETED`) skips safely until credential storage unlocks.
            if (action != Intent.ACTION_LOCKED_BOOT_COMPLETED ||
                AutomationPlatformChannel.isCredentialStorageAvailable(context)) {
                AutomationPlatformChannel.reschedulePersistedSchedules(context)
            }
        }
    }
}
