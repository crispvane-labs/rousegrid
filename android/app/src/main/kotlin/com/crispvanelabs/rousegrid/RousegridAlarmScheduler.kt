package com.crispvanelabs.rousegrid

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import org.json.JSONObject
import java.util.Calendar

object RousegridAlarmScheduler {
    const val PREFS_NAME = "rousegrid_local_prefs"
    private const val SCHEDULE_STORAGE_KEY = "rousegrid.daily_schedule.v1"
    private const val MESSAGE_STORAGE_KEY = "rousegrid.preset_message.v1"
    private const val OUTPUT_MODE_STORAGE_KEY = "rousegrid.alarm_output_mode.v1"
    private const val DEFAULT_REMINDER =
        "Do not drink coffee right after waking up — drink a full glass of water first."

    private const val ALARM_CHANNEL_ID = "rousegrid_wakeup_alarm_v1"
    private const val ALARM_SILENT_VIBRATE_CHANNEL_ID = "rousegrid_wakeup_vibrate_v1"
    private const val DAILY_ALARM_REQ_CODE = 8801
    private const val FULL_SCREEN_REQ_CODE = 8802
    const val ALARM_NOTIFICATION_ID = 8803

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

    fun scheduleNextDailyAlarm(context: Context, hour: Int, minute: Int): Map<String, Boolean> {
        val app = context.applicationContext ?: context
        val am = app.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            ?: return mapOf("osScheduled" to false, "permissionDenied" to false)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
            return mapOf("osScheduled" to false, "permissionDenied" to true)
        }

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

        val pi = alarmBroadcastPendingIntent(app, PendingIntent.FLAG_UPDATE_CURRENT)
            ?: return mapOf("osScheduled" to false, "permissionDenied" to false)
        val showIntent = PendingIntent.getActivity(
            app,
            DAILY_ALARM_REQ_CODE,
            Intent(app, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return try {
            val clockInfo = AlarmManager.AlarmClockInfo(next.timeInMillis, showIntent)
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

    fun rescheduleStoredDailyAlarmIfEnabled(context: Context) {
        try {
            val prefs = deviceProtectedContext(context)
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(SCHEDULE_STORAGE_KEY, null) ?: return
            val json = JSONObject(raw)
            val enabled = json.optBoolean("isEnabled", false)
            val hour = json.optInt("hour", -1)
            val minute = json.optInt("minute", -1)
            if (enabled && hour in 0..23 && minute in 0..59) {
                scheduleNextDailyAlarm(context, hour, minute)
            }
        } catch (_: Exception) {
        }
    }

    fun postFullScreenAlarmNotificationAndLaunch(context: Context) {
        val app = context.applicationContext ?: context
        val prefs = deviceProtectedContext(app)
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val message = prefs.getString(MESSAGE_STORAGE_KEY, null)
            ?.takeIf { it.isNotBlank() }
            ?: DEFAULT_REMINDER
        val outputMode = prefs.getString(OUTPUT_MODE_STORAGE_KEY, "audible_only") ?: "audible_only"
        val playsAudio = outputMode != "vibration_only"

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
                val activeChannelId = if (playsAudio) ALARM_CHANNEL_ID else ALARM_SILENT_VIBRATE_CHANNEL_ID
                if (playsAudio) {
                    val alarmAttrs = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    val channel = NotificationChannel(
                        ALARM_CHANNEL_ID,
                        "Wake-Up Alarm Alerts",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Full-screen wake-up spoken reminder alerts"
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                        enableVibration(true)
                        setSound(
                            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
                            alarmAttrs,
                        )
                    }
                    nm.createNotificationChannel(channel)
                } else {
                    val silentChannel = NotificationChannel(
                        ALARM_SILENT_VIBRATE_CHANNEL_ID,
                        "Wake-Up Silent Vibration Alerts",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "0 dB silent vibration-only wake-up alerts"
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                        enableVibration(true)
                        setSound(null, null)
                    }
                    nm.createNotificationChannel(silentChannel)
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
                    .apply {
                        if (playsAudio) {
                            flags = flags or Notification.FLAG_INSISTENT
                        }
                    }

                nm.notify(ALARM_NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
        }

        try {
            app.startActivity(launchIntent)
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
