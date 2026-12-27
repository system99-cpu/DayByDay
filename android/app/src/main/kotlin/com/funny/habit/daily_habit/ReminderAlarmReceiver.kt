package com.funny.habit.daily_habit

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/** 接收 AlarmManager 的提醒触发，显示通知并衔接下一次。 */
class ReminderAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ReminderScheduler.ACTION_FIRE) return
        val habitId = intent.getStringExtra(ReminderScheduler.EXTRA_HABIT_ID) ?: return
        val seriesKey = intent.getStringExtra(ReminderScheduler.EXTRA_SERIES_KEY) ?: return
        val fireAtMs = intent.getLongExtra(ReminderScheduler.EXTRA_FIRE_AT, 0L)
        val pending = goAsync()
        try {
            ReminderScheduler.handleAlarm(context.applicationContext, habitId, seriesKey, fireAtMs)
        } catch (e: Exception) {
            Log.e(TAG, "处理提醒触发失败：${e.message}")
        } finally {
            try {
                pending.finish()
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        private const val TAG = "ReminderAlarmReceiver"
    }
}
