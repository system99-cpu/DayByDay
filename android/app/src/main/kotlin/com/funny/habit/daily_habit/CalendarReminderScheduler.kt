package com.funny.habit.daily_habit

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import android.util.Log
import java.util.Calendar
import java.util.TimeZone

/**
 * 通过系统日历创建习惯提醒。
 *
 * 日历事件由系统日历应用触发，不依赖本应用进程常驻，也避免厂商后台限制。
 * 本应用只负责根据配置快照创建/重建事件。
 */
object CalendarReminderScheduler {
    private const val TAG = "CalendarReminderScheduler"
    private const val PREFS_NAME = "daily_habit_calendar_reminder"
    private const val KEY_CALENDAR_ID = "calendar_id"
    private const val KEY_EVENT_IDS = "event_ids"
    private const val CALENDAR_NAME = "至千里提醒"
    private const val ACCOUNT_NAME = "zhiqianli@local"

    fun hasPermission(context: Context): Boolean {
        if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.M) return true
        return context.checkSelfPermission(android.Manifest.permission.READ_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED &&
            context.checkSelfPermission(android.Manifest.permission.WRITE_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED
    }

    fun permissionStatus(context: Context): Map<String, Any?> {
        val granted = hasPermission(context)
        return mapOf(
            "status" to if (granted) "granted" else "denied",
            "granted" to granted,
        )
    }

    fun openSettings(context: Context): Map<String, Any?> {
        val packageUri = android.net.Uri.parse("package:${context.packageName}")
        return try {
            val intent = android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(packageUri)
                .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            mapOf("status" to "success", "opened" to true)
        } catch (e: Exception) {
            mapOf("status" to "error", "opened" to false, "message" to (e.message ?: "无法打开设置"))
        }
    }

    fun syncConfigs(context: Context, configsJson: String): ReminderScheduler.SyncResult {
        if (!hasPermission(context)) {
            return ReminderScheduler.SyncResult(
                scheduledCount = 0,
                exactAlarmAllowed = false,
            )
        }
        val configs = ReminderScheduleStore.parseConfigs(configsJson)
        ReminderScheduleStore.saveConfigs(context, configsJson)
        return reschedule(context, configs, System.currentTimeMillis())
    }

    fun rescheduleFromStore(context: Context): ReminderScheduler.SyncResult {
        if (!hasPermission(context)) {
            return ReminderScheduler.SyncResult(scheduledCount = 0, exactAlarmAllowed = false)
        }
        val configs = ReminderScheduleStore.loadConfigs(context)
        return reschedule(context, configs, System.currentTimeMillis())
    }

    private fun reschedule(
        context: Context,
        configs: List<HabitReminderConfig>,
        nowMs: Long,
    ): ReminderScheduler.SyncResult {
        val zone = TimeZone.getDefault()
        // 清理旧版 AlarmManager 遗留闹钟，避免升级后与系统日历提醒重复触发。
        ReminderScheduler.cancelAllLegacyAlarms(context)
        // 先清理本应用此前创建的所有提醒事件（含旧版本地日历），避免重复和过期事件。
        deleteManagedEvents(context)
        val calendarId = ensureCalendar(context) ?: return ReminderScheduler.SyncResult(
            scheduledCount = 0,
            exactAlarmAllowed = false,
        )

        var scheduled = 0
        val eventIds = ArrayList<Long>()
        for (config in configs) {
            for (series in ReminderScheduleLogic.seriesOf(config)) {
                val instance = ReminderScheduleLogic.nextInstance(
                    config,
                    series.time,
                    series.offsetIndex,
                    nowMs,
                    zone,
                ) ?: continue
                val eventId = createEvent(context, calendarId, config, series, instance, zone)
                if (eventId != null) {
                    eventIds.add(eventId)
                    scheduled++
                }
            }
        }
        storeEventIds(context, eventIds)
        storeCalendarId(context, calendarId)
        return ReminderScheduler.SyncResult(
            scheduledCount = scheduled,
            exactAlarmAllowed = true,
        )
    }

    /**
     * 优先使用设备上已有的、可见且参与同步的日历（如 Honor 的“Phone”日历）。
     * 这类日历由系统日历应用托管，提醒通知更可靠；避免使用本应用私有的本地日历，
     * 因为部分品牌不会为本地日历触发提醒通知。
     */
    private fun ensureCalendar(context: Context): Long? {
        val synced = findVisibleCalendar(context, syncedOnly = true)
        if (synced != null) return synced
        val visible = findVisibleCalendar(context, syncedOnly = false)
        if (visible != null) return visible
        return createCalendar(context)
    }

    private fun findVisibleCalendar(context: Context, syncedOnly: Boolean): Long? {
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
        )
        val selection = if (syncedOnly) {
            "${CalendarContract.Calendars.VISIBLE}=? AND ${CalendarContract.Calendars.SYNC_EVENTS}=?"
        } else {
            "${CalendarContract.Calendars.VISIBLE}=?"
        }
        val args = if (syncedOnly) {
            arrayOf("1", "1")
        } else {
            arrayOf("1")
        }
        return try {
            context.contentResolver.query(
                CalendarContract.Calendars.CONTENT_URI,
                projection,
                selection,
                args,
                "${CalendarContract.Calendars._ID} ASC",
            )?.use { cursor ->
                val idColumn = cursor.getColumnIndexOrThrow(CalendarContract.Calendars._ID)
                val accessColumn = cursor.getColumnIndexOrThrow(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL)
                while (cursor.moveToNext()) {
                    // 只选择可写入事件的日历，避免选中只读日历导致创建事件失败。
                    if (cursor.getInt(accessColumn) >= 500) {
                        return cursor.getLong(idColumn)
                    }
                }
                null
            }
        } catch (e: Exception) {
            Log.w(TAG, "查询日历失败：${e.message}")
            null
        }
    }

    private fun createCalendar(context: Context): Long? {
        val values = ContentValues().apply {
            put(CalendarContract.Calendars.ACCOUNT_NAME, ACCOUNT_NAME)
            put(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(CalendarContract.Calendars.NAME, CALENDAR_NAME)
            put(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME, CALENDAR_NAME)
            put(CalendarContract.Calendars.CALENDAR_COLOR, 0xFF6750A4.toInt())
            put(CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL, CalendarContract.Calendars.CAL_ACCESS_OWNER)
            put(CalendarContract.Calendars.OWNER_ACCOUNT, ACCOUNT_NAME)
            put(CalendarContract.Calendars.CALENDAR_TIME_ZONE, TimeZone.getDefault().id)
            put(CalendarContract.Calendars.SYNC_EVENTS, 0)
            put(CalendarContract.Calendars.VISIBLE, 1)
        }
        val builder = CalendarContract.Calendars.CONTENT_URI.buildUpon()
        builder.appendQueryParameter(CalendarContract.Calendars.ACCOUNT_NAME, ACCOUNT_NAME)
        builder.appendQueryParameter(CalendarContract.Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
        builder.appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        return try {
            val uri = context.contentResolver.insert(builder.build(), values)
            uri?.lastPathSegment?.toLongOrNull()
        } catch (e: Exception) {
            Log.e(TAG, "创建日历失败：${e.message}")
            null
        }
    }

    private fun createEvent(
        context: Context,
        calendarId: Long,
        config: HabitReminderConfig,
        series: ReminderSeries,
        instance: ReminderInstance,
        zone: TimeZone,
    ): Long? {
        val rrule = buildRrule(config, zone)
        val values = ContentValues().apply {
            put(CalendarContract.Events.DTSTART, instance.fireAtMs)
            put(CalendarContract.Events.DTEND, instance.fireAtMs + 60_000L)
            val eventTitle = config.calendarTitle.ifBlank { "至千里：${config.habitName}" }
            val eventDescription = config.calendarDescription.ifBlank { "到时间打卡了" }
            put(CalendarContract.Events.TITLE, eventTitle)
            put(CalendarContract.Events.DESCRIPTION, eventDescription)
            put(CalendarContract.Events.CALENDAR_ID, calendarId)
            put(CalendarContract.Events.EVENT_TIMEZONE, zone.id)
            if (rrule != null) put(CalendarContract.Events.RRULE, rrule)
            put(CalendarContract.Events.AVAILABILITY, CalendarContract.Events.AVAILABILITY_FREE)
        }
        return try {
            val uri = context.contentResolver.insert(CalendarContract.Events.CONTENT_URI, values)
            val eventId = uri?.lastPathSegment?.toLongOrNull() ?: return null
            // 提醒：事件开始时触发。
            val reminder = ContentValues().apply {
                put(CalendarContract.Reminders.EVENT_ID, eventId)
                put(CalendarContract.Reminders.MINUTES, 0)
                put(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT)
            }
            context.contentResolver.insert(CalendarContract.Reminders.CONTENT_URI, reminder)
            eventId
        } catch (e: Exception) {
            Log.e(TAG, "创建日历事件失败：${e.message}")
            null
        }
    }

    private fun buildRrule(config: HabitReminderConfig, zone: TimeZone): String? {
        val base = if (config.scheduleType == "interval") {
            val n = config.intervalDays ?: return null
            if (n < 2 || n > 365) return null
            "FREQ=DAILY;INTERVAL=$n"
        } else {
            val days = config.weekdays.mapNotNull { isoToByDay(it) }
            if (days.isEmpty()) return null
            "FREQ=WEEKLY;BYDAY=${days.joinToString(",")};INTERVAL=1"
        }
        val until = endDateUntil(config.endDate, zone)
        return if (until == null) base else "$base;UNTIL=$until"
    }

    private fun endDateUntil(endDate: String?, zone: TimeZone): String? {
        if (endDate.isNullOrBlank()) return null
        val parts = endDate.trim().split("-")
        if (parts.size != 3) return null
        val year = parts[0].toIntOrNull() ?: return null
        val month = parts[1].toIntOrNull() ?: return null
        val day = parts[2].toIntOrNull() ?: return null
        val local = Calendar.getInstance(zone).apply {
            clear()
            set(year, month - 1, day, 23, 59, 59)
            set(Calendar.MILLISECOND, 0)
        }
        if (local.get(Calendar.YEAR) != year ||
            local.get(Calendar.MONTH) != month - 1 ||
            local.get(Calendar.DAY_OF_MONTH) != day
        ) {
            return null
        }
        val utc = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            timeInMillis = local.timeInMillis
        }
        return String.format(
            java.util.Locale.US,
            "%04d%02d%02dT%02d%02d%02dZ",
            utc.get(Calendar.YEAR),
            utc.get(Calendar.MONTH) + 1,
            utc.get(Calendar.DAY_OF_MONTH),
            utc.get(Calendar.HOUR_OF_DAY),
            utc.get(Calendar.MINUTE),
            utc.get(Calendar.SECOND),
        )
    }

    private fun isoToByDay(iso: Int): String? = when (iso) {
        1 -> "MO"
        2 -> "TU"
        3 -> "WE"
        4 -> "TH"
        5 -> "FR"
        6 -> "SA"
        7 -> "SU"
        else -> null
    }

    /** 删除本应用此前创建的所有提醒事件（按标题前缀匹配），避免误删用户其它日程。 */
    private fun deleteManagedEvents(context: Context) {
        try {
            context.contentResolver.query(
                CalendarContract.Events.CONTENT_URI,
                arrayOf(CalendarContract.Events._ID),
                "${CalendarContract.Events.TITLE} LIKE ? OR ${CalendarContract.Events.TITLE} LIKE ?",
                arrayOf("至千里：%", "Zhiqianli: %"),
                null,
            )?.use { cursor ->
                val idColumn = cursor.getColumnIndexOrThrow(CalendarContract.Events._ID)
                while (cursor.moveToNext()) {
                    val eventId = cursor.getLong(idColumn)
                    try {
                        context.contentResolver.delete(
                            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, eventId),
                            null,
                            null,
                        )
                    } catch (e: Exception) {
                        Log.w(TAG, "删除提醒事件失败：${e.message}")
                    }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "查询提醒事件失败：${e.message}")
        }
    }

    private fun storeCalendarId(context: Context, calendarId: Long) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putLong(KEY_CALENDAR_ID, calendarId).apply()
    }

    private fun storeEventIds(context: Context, ids: List<Long>) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit().putString(KEY_EVENT_IDS, ids.joinToString(",")).apply()
    }
}
