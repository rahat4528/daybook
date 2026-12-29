package com.daybook.daybook.automation

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.UserManager
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Native bridge for Part 16 Modes & Automations.
 *
 * Policy note (Amendment D):
 * - Schedule triggers and mode schedules use INEXACT alarms (`setAndAllowWhileIdle`).
 * - Exact `setAlarmClock()` stays strictly reserved for Wake Quest alarms.
 * - `ACCESS_NOTIFICATION_POLICY` (DND) is optional and user-granted in system settings.
 * - `READ_CALENDAR` is intentionally absent until Part 26.
 */
class AutomationPlatformChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.daybook.daybook/automation_engine"
        const val PREFS_NAME = "daybook_automation_prefs"
        const val KEY_SCHEDULES_JSON = "persisted_schedules_json"
        const val KEY_PENDING_FIRED_JSON = "pending_fired_events_json"
        const val ACTION_TRIGGER = "com.daybook.daybook.AUTOMATION_TRIGGER"
        private const val MAX_PENDING_EVENTS = 50

        /**
         * Returns false while Android is in Direct Boot (pre-unlock), preventing
         * `IllegalStateException` when accessing credential-encrypted prefs.
         */
        fun isCredentialStorageAvailable(context: Context): Boolean {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                val um = context.getSystemService(Context.USER_SERVICE) as? UserManager
                return um?.isUserUnlocked ?: false
            }
            return true
        }

        fun recordFiredEvent(context: Context, scheduleId: String, kind: String, firedAtMs: Long) {
            if (!isCredentialStorageAvailable(context)) return
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val existingRaw = prefs.getString(KEY_PENDING_FIRED_JSON, "[]") ?: "[]"
                val arr = try {
                    JSONArray(existingRaw)
                } catch (_: Exception) {
                    JSONArray()
                }
                val evt = JSONObject()
                    .put("id", scheduleId)
                    .put("kind", kind)
                    .put("firedAtMs", firedAtMs)
                arr.put(evt)

                // Bound queue length so repeated offline firings cannot grow prefs unbounded.
                val bounded = if (arr.length() > MAX_PENDING_EVENTS) {
                    val trimmed = JSONArray()
                    for (i in (arr.length() - MAX_PENDING_EVENTS) until arr.length()) {
                        trimmed.put(arr.get(i))
                    }
                    trimmed
                } else {
                    arr
                }

                prefs.edit()
                    .putString(KEY_PENDING_FIRED_JSON, bounded.toString())
                    .apply()
            } catch (_: Exception) {
                // Keep receiver crash-safe.
            }
        }

        fun reschedulePersistedSchedules(context: Context) {
            if (!isCredentialStorageAvailable(context)) return
            try {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_SCHEDULES_JSON, "[]") ?: "[]"
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    val id = obj.optString("id")
                    val hour = obj.optInt("hour", -1)
                    val minute = obj.optInt("minute", -1)
                    val kind = obj.optString("kind", "rule")
                    if (id.isEmpty() || hour !in 0..23 || minute !in 0..59) continue

                    scheduleInexactDaily(context, alarmManager, id, kind, hour, minute)
                }
            } catch (_: Exception) {
                // Keep receiver crash-safe on malformed prefs or locked storage.
            }
        }

        private fun extractScheduleIds(rawJson: String): Set<String> {
            val ids = mutableSetOf<String>()
            try {
                val arr = JSONArray(rawJson)
                for (i in 0 until arr.length()) {
                    val id = arr.getJSONObject(i).optString("id")
                    if (id.isNotEmpty()) ids.add(id)
                }
            } catch (_: Exception) {}
            return ids
        }

        private fun cancelInexactSchedule(
            context: Context,
            alarmManager: AlarmManager,
            scheduleId: String
        ) {
            val intent = Intent(context, AutomationReceiver::class.java).apply {
                action = ACTION_TRIGGER
            }
            val pi = PendingIntent.getBroadcast(
                context,
                ("auto_$scheduleId").hashCode(),
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pi != null) {
                alarmManager.cancel(pi)
                pi.cancel()
            }
        }

        private fun scheduleInexactDaily(
            context: Context,
            alarmManager: AlarmManager,
            scheduleId: String,
            kind: String,
            hour: Int,
            minute: Int
        ) {
            val cal = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) {
                    add(Calendar.DAY_OF_YEAR, 1)
                }
            }

            val intent = Intent(context, AutomationReceiver::class.java).apply {
                action = ACTION_TRIGGER
                putExtra("SCHEDULE_ID", scheduleId)
                putExtra("SCHEDULE_KIND", kind)
            }
            val pi = PendingIntent.getBroadcast(
                context,
                ("auto_$scheduleId").hashCode(),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            // Explicitly INEXACT (Amendment D): avoids exact alarm policy overuse.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val notificationManager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        when (call.method) {
            "hasDndPermission" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    result.success(notificationManager.isNotificationPolicyAccessGranted)
                } else {
                    result.success(true)
                }
            }
            "openDndPermissionSettings" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK
                    }
                    context.startActivity(intent)
                }
                result.success(true)
            }
            "setDndEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                    !notificationManager.isNotificationPolicyAccessGranted
                ) {
                    result.success(false)
                    return
                }
                val filter = if (enabled) {
                    NotificationManager.INTERRUPTION_FILTER_PRIORITY
                } else {
                    NotificationManager.INTERRUPTION_FILTER_ALL
                }
                notificationManager.setInterruptionFilter(filter)
                result.success(true)
            }
            "syncInexactSchedules" -> {
                if (!isCredentialStorageAvailable(context)) {
                    result.success(false)
                    return
                }
                val rawList = call.argument<List<Map<String, Any>>>("schedules") ?: emptyList()
                val arr = JSONArray()
                val newIds = mutableSetOf<String>()
                for (item in rawList) {
                    val obj = JSONObject(item)
                    arr.put(obj)
                    val id = obj.optString("id")
                    if (id.isNotEmpty()) newIds.add(id)
                }

                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val previousIds = extractScheduleIds(
                    prefs.getString(KEY_SCHEDULES_JSON, "[]") ?: "[]"
                )
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                for (removedId in (previousIds - newIds)) {
                    cancelInexactSchedule(context, alarmManager, removedId)
                }

                prefs.edit()
                    .putString(KEY_SCHEDULES_JSON, arr.toString())
                    .apply()
                reschedulePersistedSchedules(context)
                result.success(true)
            }
            "consumePendingFiredSchedules" -> {
                if (!isCredentialStorageAvailable(context)) {
                    result.success(emptyList<Map<String, Any>>())
                    return
                }
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_PENDING_FIRED_JSON, "[]") ?: "[]"
                prefs.edit().remove(KEY_PENDING_FIRED_JSON).apply()

                val output = mutableListOf<Map<String, Any>>()
                try {
                    val arr = JSONArray(raw)
                    for (i in 0 until arr.length()) {
                        val obj = arr.getJSONObject(i)
                        output.add(
                            mapOf(
                                "id" to obj.optString("id"),
                                "kind" to obj.optString("kind", "rule"),
                                "firedAtMs" to obj.optLong("firedAtMs", 0L)
                            )
                        )
                    }
                } catch (_: Exception) {}
                result.success(output)
            }
            else -> result.notImplemented()
        }
    }
}
