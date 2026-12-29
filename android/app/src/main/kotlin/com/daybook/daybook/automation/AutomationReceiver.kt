package com.daybook.daybook.automation

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives inexact schedule triggers for Part 16 Modes & Automations,
 * queues the fired trigger for the Flutter runtime, and re-arms the next
 * day's inexact window.
 */
class AutomationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != AutomationPlatformChannel.ACTION_TRIGGER) return
        val scheduleId = intent.getStringExtra("SCHEDULE_ID") ?: return
        val kind = intent.getStringExtra("SCHEDULE_KIND") ?: "rule"

        AutomationPlatformChannel.recordFiredEvent(
            context = context,
            scheduleId = scheduleId,
            kind = kind,
            firedAtMs = System.currentTimeMillis()
        )

        // Re-arm next occurrence (inexact).
        AutomationPlatformChannel.reschedulePersistedSchedules(context)
    }
}
