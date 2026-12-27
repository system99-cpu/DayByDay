package com.funny.habit.daily_habit

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * 系统事件恢复提醒：开机、应用升级、系统日期/时间/时区变化、精确闹钟权限变化。
 * 直接依据本地保存的配置快照重建闹钟，不需要 Flutter 正在运行。
 */
class ReminderSystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            ACTION_EXACT_ALARM_PERMISSION_CHANGED,
            -> {
                try {
                    val result = ReminderScheduler.rescheduleFromStore(context.applicationContext)
                    Log.i(
                        TAG,
                        "系统事件 ${intent.action} 后恢复提醒：已安排 ${result.scheduledCount} 条",
                    )
                } catch (e: Exception) {
                    Log.e(TAG, "恢复提醒失败：${e.message}")
                }
            }
        }
    }

    companion object {
        private const val TAG = "ReminderSystemReceiver"
        private const val ACTION_EXACT_ALARM_PERMISSION_CHANGED =
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED"
    }
}
