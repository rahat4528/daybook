package com.daybook.daybook.automation

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives inexact schedule triggers for Part 16 Modes & Automations,
 * records the pending trigger id for the Flutter runtime, and re-arms
 * the next day's inexact window.
 */
class AutomationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != AutomationPlatformChannel.ACTION_TRIGGER) return
        val scheduleId = intent.getStringExtra("SCHEDULE_ID") ?: return
        val kind = intent.getStringExtra("SCHEDULE_KIND") ?: "rule"

        val prefs = context.getSharedPreferences(
            AutomationPlatformChannel.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        prefs.edit()
            .putString("last_fired_schedule_id", scheduleId)
            .putString("last_fired_schedule_kind", kind)
            .putLong("last_fired_at_ms", System.currentTimeMillis())
            .apply()

        // Re-arm next occurrence (inexact).
        AutomationPlatformChannel.reschedulePersistedSchedules(context)
    }
}
