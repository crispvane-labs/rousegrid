package com.crispvanelabs.rousegrid

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-registers Rousegrid's armed daily wake-up alarm across device reboots
 * (including Direct Boot before first unlock), app updates, Daylight Saving Time
 * or timezone travel, manual clock changes, and exact-alarm permission updates
 * (`Region, Time Zone & Daylight Saving Sync`).
 */
class RousegridBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED,
            -> RousegridAlarmScheduler.rescheduleStoredDailyAlarmIfEnabled(context)
        }
    }
}
