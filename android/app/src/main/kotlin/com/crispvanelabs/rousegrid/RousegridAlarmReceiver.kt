package com.crispvanelabs.rousegrid

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class RousegridAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_DAILY_ALARM) return
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_ALARM_TRIGGERED, true)
        }
        try {
            context.startActivity(launchIntent)
        } catch (_: Exception) {
        }
    }

    companion object {
        const val ACTION_DAILY_ALARM = "com.crispvanelabs.rousegrid.ACTION_DAILY_ALARM"
        const val EXTRA_ALARM_TRIGGERED = "rousegrid_alarm_triggered"
    }
}
