package com.funny.habit.daily_habit

import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import java.util.TimeZone

/**
 * 基于 AlarmManager 的习惯定时提醒调度。
 *
 * 每条提醒序列（习惯 + 提醒时间 + 重复序号）只保留下一次闹钟：
 * 触发后由接收器通知并安排下一天（或下一个计划日）的同一序列。
 */
object ReminderScheduler {
    private const val TAG = "ReminderScheduler"
    const val ACTION_FIRE = "com.funny.habit.daily_habit.action.FIRE_REMINDER"
    const val EXTRA_HABIT_ID = "habit_id"
    const val EXTRA_SERIES_KEY = "series_key"
    const val EXTRA_FIRE_AT = "fire_at_ms"
    private const val REMINDER_URI_PREFIX = "dailyhabit://reminder/"

    data class SyncResult(
        val scheduledCount: Int,
        val exactAlarmAllowed: Boolean,
    ) {
        fun toMap(): Map<String, Any?> = mapOf(
            "status" to "success",
            "scheduledCount" to scheduledCount,
            "exactAlarmAllowed" to exactAlarmAllowed,
        )
    }

    private fun alarmManager(context: Context) =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    fun canScheduleExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return try {
            alarmManager(context).canScheduleExactAlarms()
        } catch (_: Exception) {
            false
        }
    }

    fun exactAlarmStatus(context: Context): Map<String, Any?> {
        val sdk = Build.VERSION.SDK_INT
        if (sdk < Build.VERSION_CODES.S) {
            return mapOf(
                "status" to "allowed",
                "sdkInt" to sdk,
                "exactAlarmPermissionRequired" to false,
                "canScheduleExactAlarms" to true,
            )
        }
        val allowed = canScheduleExact(context)
        return mapOf(
            "status" to if (allowed) "allowed" else "denied",
            "sdkInt" to sdk,
            "exactAlarmPermissionRequired" to true,
            "canScheduleExactAlarms" to allowed,
        )
    }

    fun openExactAlarmSettings(context: Context, activity: Activity?): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return mapOf("status" to "success", "opened" to false, "reason" to "not_required")
        }
        val packageUri = Uri.parse("package:${context.packageName}")
        return try {
            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, packageUri)
            if (activity != null) {
                activity.startActivity(intent)
            } else {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(intent)
            }
            mapOf("status" to "success", "opened" to true)
        } catch (e: Exception) {
            Log.w(TAG, "打开精确闹钟设置页失败，尝试应用详情页：${e.message}")
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(packageUri)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(fallback)
                mapOf("status" to "success", "opened" to true)
            } catch (e2: Exception) {
                Log.e(TAG, "打开系统设置失败：${e2.message}")
                mapOf(
                    "status" to "error",
                    "opened" to false,
                    "message" to (e2.message ?: "无法打开系统设置"),
                )
            }
        }
    }

    fun batteryOptimizationStatus(context: Context): Map<String, Any?> {
        val pm = context.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
        val ignored = try {
            pm.isIgnoringBatteryOptimizations(context.packageName)
        } catch (_: Exception) {
            false
        }
        return mapOf(
            "status" to if (ignored) "ignored" else "not_ignored",
            "ignored" to ignored,
        )
    }

    fun openBatteryOptimizationSettings(context: Context, activity: Activity?): Map<String, Any?> {
        val packageUri = Uri.parse("package:${context.packageName}")
        return try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, packageUri)
            if (activity != null) {
                activity.startActivity(intent)
            } else {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(intent)
            }
            mapOf("status" to "success", "opened" to true)
        } catch (e: Exception) {
            Log.w(TAG, "打开电池优化设置失败，尝试系统设置列表：${e.message}")
            try {
                val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(fallback)
                mapOf("status" to "success", "opened" to true)
            } catch (e2: Exception) {
                Log.e(TAG, "打开电池优化设置失败：${e2.message}")
                mapOf(
                    "status" to "error",
                    "opened" to false,
                    "message" to (e2.message ?: "无法打开电池优化设置"),
                )
            }
        }
    }

    /** Flutter 推送新配置快照后整体重排：通过系统日历重建提醒事件。 */
    fun syncConfigs(context: Context, configsJson: String): SyncResult {
        return CalendarReminderScheduler.syncConfigs(context, configsJson)
    }

    /** 读取已保存快照，从当前时刻重建系统日历提醒事件。 */
    fun rescheduleFromStore(context: Context): SyncResult {
        return CalendarReminderScheduler.rescheduleFromStore(context)
    }

    private fun reschedule(
        context: Context,
        configs: List<HabitReminderConfig>,
        nowMs: Long,
    ): SyncResult {
        val zone = TimeZone.getDefault()
        val instances = ReminderScheduleLogic.nextInstances(configs, nowMs, zone)
        val newKeys = instances.map { it.seriesKey }.toSet()
        val previousKeys = ReminderScheduleStore.getScheduledKeys(context)
        for (key in previousKeys - newKeys) {
            cancelSeries(context, key)
        }
        var scheduled = 0
        for (instance in instances) {
            if (setAlarm(context, instance)) scheduled++
        }
        ReminderScheduleStore.setScheduledKeys(context, newKeys)
        return SyncResult(
            scheduledCount = scheduled,
            exactAlarmAllowed = canScheduleExact(context),
        )
    }

    private fun setAlarm(context: Context, instance: ReminderInstance): Boolean {
        return try {
            val am = alarmManager(context)
            val pi = pendingIntent(
                context,
                instance.seriesKey,
                instance.habitId,
                instance.fireAtMs,
                PendingIntent.FLAG_UPDATE_CURRENT,
            ) ?: return false
            if (canScheduleExact(context)) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, instance.fireAtMs, pi)
            } else {
                // 未授予精确闹钟权限：退回非精确闹钟，提醒仍会触发但可能延迟。
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, instance.fireAtMs, pi)
            }
            true
        } catch (e: Exception) {
            Log.e(TAG, "设置提醒闹钟失败：${e.message}")
            false
        }
    }

    /**
     * 为某条序列安排严格晚于 [afterMs] 的下一次闹钟；返回安排成功的实例或 null。
     * 供接收器在触发后衔接下一天/下一个计划日。
     */
    fun scheduleNextForSeries(
        context: Context,
        config: HabitReminderConfig,
        time: String,
        offsetIndex: Int,
        afterMs: Long,
        zone: TimeZone,
    ): ReminderInstance? {
        val instance = ReminderScheduleLogic.nextInstance(
            config,
            time,
            offsetIndex,
            afterMs,
            zone,
        ) ?: return null
        if (!setAlarm(context, instance)) return null
        val keys = ReminderScheduleStore.getScheduledKeys(context).toMutableSet()
        keys.add(instance.seriesKey)
        ReminderScheduleStore.setScheduledKeys(context, keys)
        return instance
    }

    fun cancelSeries(context: Context, seriesKey: String) {
        try {
            val am = alarmManager(context)
            val pi = pendingIntent(
                context,
                seriesKey,
                "",
                0L,
                PendingIntent.FLAG_NO_CREATE,
            )
            if (pi != null) {
                am.cancel(pi)
                pi.cancel()
            }
        } catch (e: Exception) {
            Log.w(TAG, "取消提醒闹钟失败：${e.message}")
        }
    }

    private fun pendingIntent(
        context: Context,
        seriesKey: String,
        habitId: String,
        fireAtMs: Long,
        extraFlags: Int,
    ): PendingIntent? {
        val intent = Intent(context, ReminderAlarmReceiver::class.java).apply {
            action = ACTION_FIRE
            data = Uri.parse(REMINDER_URI_PREFIX + Uri.encode(seriesKey))
            putExtra(EXTRA_HABIT_ID, habitId)
            putExtra(EXTRA_SERIES_KEY, seriesKey)
            putExtra(EXTRA_FIRE_AT, fireAtMs)
        }
        return PendingIntent.getBroadcast(
            context,
            ReminderScheduleLogic.requestCodeFor(seriesKey),
            intent,
            extraFlags or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /**
     * 闹钟触发：校验配置仍然有效、今天未被达标抑制后显示通知，并衔接下一次。
     */
    fun handleAlarm(context: Context, habitId: String, seriesKey: String, fireAtMs: Long) {
        val zone = TimeZone.getDefault()
        val now = System.currentTimeMillis()
        val config = ReminderScheduleStore.loadConfigs(context).firstOrNull { it.habitId == habitId }
            ?: return
        val parts = seriesKey.split("|")
        if (parts.size != 3 || parts[0] != habitId) return
        val time = parts[1]
        val offsetIndex = parts[2].toIntOrNull() ?: return
        val series = ReminderScheduleLogic.seriesOf(config)
        if (series.none { it.seriesKey == seriesKey }) return

        val suppressed = config.suppressToday &&
            ReminderScheduleLogic.isSameLocalDay(fireAtMs, now, zone)
        if (!suppressed) {
            val notifier = ReminderNotifications(context)
            val soundRepeatCount =
                config.times.firstOrNull { it.time.trim() == time.trim() }?.soundRepeatCount ?: 1
            // 主动播放声音/振动，避免系统降级通知为静音时无感知。
            notifier.playReminderAlert(config.soundUri, soundRepeatCount)
            notifier.showHabitReminder(
                habitId = habitId,
                habitName = config.habitName,
                seriesKey = seriesKey,
                rawSoundUri = config.soundUri,
            )
        }
        // 以当前时刻为下界：错过的实例不补发，直接安排下一次。
        val nextAfter = if (now > fireAtMs) now else fireAtMs + 1000L
        scheduleNextForSeries(context, config, time, offsetIndex, nextAfter, zone)
    }

    /** 读取待处理的提醒点击 habitId（启动时使用）。 */
    fun pendingTapHabitId(intent: Intent?): String? {
        val id = intent?.getStringExtra(ReminderNotifications.EXTRA_REMINDER_HABIT_ID)
        return if (id.isNullOrBlank()) null else id
    }
}
