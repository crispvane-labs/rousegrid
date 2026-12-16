package com.crispvanelabs.rousegrid

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import org.json.JSONObject
import java.util.Calendar

object RousegridAlarmScheduler {
    const val PREFS_NAME = "rousegrid_local_prefs"
    private const val SCHEDULE_STORAGE_KEY = "rousegrid.daily_schedule.v1"
    private const val MESSAGE_STORAGE_KEY = "rousegrid.preset_message.v1"
    private const val OUTPUT_MODE_STORAGE_KEY = "rousegrid.alarm_output_mode.v1"
    private const val DEFAULT_REMINDER =
        "Do not drink coffee right after waking up — drink a full glass of water first."

    private const val LEGACY_ALARM_CHANNEL_V3 = "rousegrid_wakeup_alarm_v3"
    private const val LEGACY_VIBRATE_CHANNEL_V2 = "rousegrid_wakeup_vibrate_v2"
    private const val LEGACY_AUDIBLE_VIBRATE_CHANNEL_V4 = "rousegrid_wakeup_audible_vibrate_v4"
    private const val ALARM_AUDIBLE_ONLY_CHANNEL_ID = "rousegrid_wakeup_audible_only_v4"
    private const val ALARM_AUDIBLE_VIBRATE_CHANNEL_ID = "rousegrid_wakeup_audible_vibrate_sync_v5"
    private const val ALARM_SILENT_VIBRATE_CHANNEL_ID = "rousegrid_wakeup_vibrate_only_v4"
    private const val SINGLE_PULSE_DURATION_MS = 280L
    private val WAKEUP_VIBRATION_PATTERN = longArrayOf(0L, SINGLE_PULSE_DURATION_MS)
    private const val DAILY_ALARM_REQ_CODE = 8801
    private const val FULL_SCREEN_REQ_CODE = 8802
    const val ALARM_NOTIFICATION_ID = 8803

    fun isFocusOrDoNotDisturbActive(context: Context): Boolean {
        val app = context.applicationContext ?: context
        val nm = app.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return false
        val filter = nm.currentInterruptionFilter
        return filter != NotificationManager.INTERRUPTION_FILTER_ALL &&
            filter != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
    }

    fun readFocusOrDoNotDisturbMap(context: Context): Map<String, Any> {
        return mapOf(
            "isActive" to isFocusOrDoNotDisturbActive(context),
            "modeLabel" to "Do Not Disturb",
        )
    }

    fun deviceProtectedContext(context: Context): Context {
        val app = context.applicationContext ?: context
        return app.createDeviceProtectedStorageContext() ?: app
    }

    private fun alarmBroadcastPendingIntent(context: Context, flags: Int): PendingIntent? {
        val app = context.applicationContext ?: context
        val intent = Intent(app, RousegridAlarmReceiver::class.java).apply {
            action = RousegridAlarmReceiver.ACTION_DAILY_ALARM
        }
        return PendingIntent.getBroadcast(
            app,
            DAILY_ALARM_REQ_CODE,
            intent,
            flags or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun scheduleNextDailyAlarm(
        context: Context,
        hour: Int,
        minute: Int,
        explicitTargetMillis: Long? = null,
    ): Map<String, Boolean> {
        val app = context.applicationContext ?: context
        val am = app.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return mapOf("osScheduled" to false, "permissionDenied" to false)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
            return mapOf("osScheduled" to false, "permissionDenied" to true)
        }

        val nowMillis = System.currentTimeMillis()
        val triggerMillis = if (explicitTargetMillis != null && explicitTargetMillis > nowMillis) {
            explicitTargetMillis
        } else {
            val now = Calendar.getInstance()
            val next = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (!after(now)) {
                    add(Calendar.DAY_OF_MONTH, 1)
                }
            }
            next.timeInMillis
        }

        val pi = alarmBroadcastPendingIntent(app, PendingIntent.FLAG_UPDATE_CURRENT)
            ?: return mapOf("osScheduled" to false, "permissionDenied" to false)
        val showIntent = PendingIntent.getActivity(
            app,
            DAILY_ALARM_REQ_CODE,
            Intent(app, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return try {
            val clockInfo = AlarmManager.AlarmClockInfo(triggerMillis, showIntent)
            am.setAlarmClock(clockInfo, pi)
            mapOf("osScheduled" to true, "permissionDenied" to false)
        } catch (_: SecurityException) {
            mapOf("osScheduled" to false, "permissionDenied" to true)
        } catch (_: Exception) {
            mapOf("osScheduled" to false, "permissionDenied" to false)
        }
    }

    fun cancelDailyAlarm(context: Context) {
        val app = context.applicationContext ?: context
        val am = app.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pi = alarmBroadcastPendingIntent(app, PendingIntent.FLAG_NO_CREATE) ?: return
        am.cancel(pi)
        pi.cancel()
    }

    fun rescheduleStoredDailyAlarmIfEnabled(context: Context, fromFiredReceiver: Boolean = false) {
        try {
            val prefs = deviceProtectedContext(context)
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(SCHEDULE_STORAGE_KEY, null) ?: return
            val json = JSONObject(raw)
            val enabled = json.optBoolean("isEnabled", false)
            val hour = json.optInt("hour", -1)
            val minute = json.optInt("minute", -1)
            val repeatPreset = json.optString("repeatPreset", "DAILY")
            val startDateIso = json.optString("startDateIso", "")
            if (fromFiredReceiver && repeatPreset == "NONE" && startDateIso.isNotBlank()) {
                cancelDailyAlarm(context)
                return
            }
            if (enabled && hour in 0..23 && minute in 0..59) {
                scheduleNextDailyAlarm(context, hour, minute)
            }
        } catch (_: Exception) {
        }
    }

    fun postFullScreenAlarmNotificationAndLaunch(context: Context) {
        val app = context.applicationContext ?: context
        if (isFocusOrDoNotDisturbActive(app)) {
            // Strict Focus / Do Not Disturb limit: do not sound, do not vibrate, no visual pop-up.
            dismissAlarmNotification(app)
            return
        }
        val prefs = deviceProtectedContext(app)
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val message = prefs.getString(MESSAGE_STORAGE_KEY, null)
            ?.takeIf { it.isNotBlank() }
            ?: DEFAULT_REMINDER
        val outputMode = prefs.getString(OUTPUT_MODE_STORAGE_KEY, "audible_only") ?: "audible_only"
        val isSilentVibrationOnly = outputMode == "vibration_only"

        val launchIntent = Intent(app, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(RousegridAlarmReceiver.EXTRA_ALARM_TRIGGERED, true)
        }
        val fullScreenPi = PendingIntent.getActivity(
            app,
            FULL_SCREEN_REQ_CODE,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        try {
            val nm = app.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (nm != null) {
                runCatching { nm.deleteNotificationChannel(LEGACY_ALARM_CHANNEL_V3) }
                runCatching { nm.deleteNotificationChannel(LEGACY_VIBRATE_CHANNEL_V2) }
                runCatching { nm.deleteNotificationChannel(LEGACY_AUDIBLE_VIBRATE_CHANNEL_V4) }

                // Android NotificationChannel vibration settings are immutable per channel ID
                // once created, so each output mode uses its own dedicated channel ID.
                // In 'audible_and_vibration', the notification channel itself does not emit an
                // unpaired early buzz so that MainActivity/AlarmSequencerController pairs 1
                // single vibration simultaneously with each individual audible alarm tone.
                val activeChannelId = when (outputMode) {
                    "audible_and_vibration" -> {
                        val ch = NotificationChannel(
                            ALARM_AUDIBLE_VIBRATE_CHANNEL_ID,
                            "Wake-Up Alarm Alerts (Audible + Tone-Paired Vibration)",
                            NotificationManager.IMPORTANCE_HIGH,
                        ).apply {
                            description = "Full-screen wake-up spoken reminder alerts with 1 vibration paired simultaneously per audible alarm tone"
                            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                            setBypassDnd(false)
                            enableVibration(false)
                            setSound(null, null)
                        }
                        nm.createNotificationChannel(ch)
                        ALARM_AUDIBLE_VIBRATE_CHANNEL_ID
                    }
                    "vibration_only" -> {
                        val ch = NotificationChannel(
                            ALARM_SILENT_VIBRATE_CHANNEL_ID,
                            "Wake-Up Silent Vibration Alerts",
                            NotificationManager.IMPORTANCE_HIGH,
                        ).apply {
                            description = "0 dB silent vibration-only wake-up alerts"
                            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                            setBypassDnd(false)
                            enableVibration(true)
                            vibrationPattern = WAKEUP_VIBRATION_PATTERN
                            setSound(null, null)
                        }
                        nm.createNotificationChannel(ch)
                        ALARM_SILENT_VIBRATE_CHANNEL_ID
                    }
                    else -> {
                        val ch = NotificationChannel(
                            ALARM_AUDIBLE_ONLY_CHANNEL_ID,
                            "Wake-Up Alarm Alerts (Audible Only)",
                            NotificationManager.IMPORTANCE_HIGH,
                        ).apply {
                            description = "Full-screen wake-up spoken reminder alerts (speaker only)"
                            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                            setBypassDnd(false)
                            enableVibration(false)
                            setSound(null, null)
                        }
                        nm.createNotificationChannel(ch)
                        ALARM_AUDIBLE_ONLY_CHANNEL_ID
                    }
                }

                val notification = Notification.Builder(app, activeChannelId)
                    .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                    .setContentTitle("Rousegrid Wake-Up Reminder")
                    .setContentText(message)
                    .setStyle(Notification.BigTextStyle().bigText(message))
                    .setCategory(Notification.CATEGORY_ALARM)
                    .setVisibility(Notification.VISIBILITY_PUBLIC)
                    .setOngoing(true)
                    .setAutoCancel(true)
                    .setContentIntent(fullScreenPi)
                    .setFullScreenIntent(fullScreenPi, true)
                    .build()

                nm.notify(ALARM_NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
        }

        if (isSilentVibrationOnly) {
            emitInitialWakeupHardwareVibration(app)
        }

        try {
            app.startActivity(launchIntent)
        } catch (_: Exception) {
        }
    }

    private fun emitInitialWakeupHardwareVibration(context: Context) {
        try {
            val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                    ?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator == null || !vibrator.hasVibrator()) return
            val effect = if (vibrator.hasAmplitudeControl()) {
                VibrationEffect.createOneShot(SINGLE_PULSE_DURATION_MS, 255)
            } else {
                VibrationEffect.createOneShot(
                    SINGLE_PULSE_DURATION_MS,
                    VibrationEffect.DEFAULT_AMPLITUDE,
                )
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                vibrator.vibrate(
                    effect,
                    VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM),
                )
            } else {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                @Suppress("DEPRECATION")
                vibrator.vibrate(effect, attrs)
            }
        } catch (_: Exception) {
        }
    }

    fun dismissAlarmNotification(context: Context) {
        try {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(ALARM_NOTIFICATION_ID)
        } catch (_: Exception) {
        }
    }
}
