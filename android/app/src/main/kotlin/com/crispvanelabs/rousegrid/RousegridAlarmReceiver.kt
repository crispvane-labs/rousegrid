package com.crispvanelabs.rousegrid

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class RousegridAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_DAILY_ALARM) return
        // Immediately schedule the next occurrence (or disarm one-time event) before launching UI (`CRIT-04`).
        RousegridAlarmScheduler.rescheduleStoredDailyAlarmIfEnabled(context, fromFiredReceiver = true)
        RousegridAlarmScheduler.postFullScreenAlarmNotificationAndLaunch(context)
    }

    companion object {
        const val ACTION_DAILY_ALARM = "com.crispvanelabs.rousegrid.ACTION_DAILY_ALARM"
        const val EXTRA_ALARM_TRIGGERED = "rousegrid_alarm_triggered"
    }
}
