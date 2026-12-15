package com.crispvanelabs.rousegrid

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-registers Rousegrid's armed daily wake-up alarm across device reboots
 * (including Direct Boot before first unlock), app updates, and manual clock
 * or timezone changes (`CRIT-04`).
 */
class RousegridBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            -> RousegridAlarmScheduler.rescheduleStoredDailyAlarmIfEnabled(context)
        }
    }
}
