package com.funny.habit.daily_habit

import java.util.Calendar
import java.util.TimeZone

/** 单个提醒时间点：HH:mm 与重复次数（1–3）。 */
data class ReminderTimeSpec(
    val time: String,
    val repeatCount: Int,
    val soundRepeatCount: Int = 1,
)

/**
 * 一个习惯参与提醒调度的配置快照，由 Flutter 层在状态变化时整体推送。
 *
 * [suppressToday] 表示今天已达到每日目标，今天尚未触发的提醒不再安排。
 */
data class HabitReminderConfig(
    val habitId: String,
    val habitName: String,
    val scheduleType: String,
    val weekdays: List<Int>,
    val intervalDays: Int?,
    val startDate: String?,
    val endDate: String?,
    val times: List<ReminderTimeSpec>,
    val soundUri: String?,
    val suppressToday: Boolean,
    val calendarTitle: String = "",
    val calendarDescription: String = "",
)

/** 一条提醒序列：同一习惯、同一提醒时间点、同一重复序号（T/T+5/T+10）。 */
data class ReminderSeries(
    val habitId: String,
    val time: String,
    val offsetIndex: Int,
    val soundUri: String?,
) {
    val seriesKey: String get() = ReminderScheduleLogic.seriesKey(habitId, time, offsetIndex)
}

/** 下一次要触发的提醒实例。 */
data class ReminderInstance(
    val seriesKey: String,
    val habitId: String,
    val habitName: String,
    val time: String,
    val offsetIndex: Int,
    val fireAtMs: Long,
    val soundUri: String?,
)

/**
 * 提醒排期的纯逻辑（不依赖 Android API，可用 JVM 单元测试验证）。
 *
 * 规则：
 * - 每个提醒时间 T 按 repeatCount 产生 T、T+5、T+10。
 * - 只在计划日触发（weekdays 或 interval）。
 * - 不跨日：T+偏移超过当天 23:59 的实例直接丢弃。
 * - 不补发：只安排严格晚于给定时刻的实例。
 * - suppressToday 为 true 时不安排今天的实例。
 */
object ReminderScheduleLogic {
    const val REPEAT_INTERVAL_MINUTES = 5
    const val MIN_REPEAT_COUNT = 1
    const val MAX_REPEAT_COUNT = 3
    const val MAX_SEARCH_DAYS = 400
    private const val REQUEST_CODE_COLLISION_GUARD = 1

    private val timeRegex = Regex("^(\\d{2}):(\\d{2})$")
    private val dateRegex = Regex("^(\\d{4})-(\\d{2})-(\\d{2})$")

    fun parseTimeMinutes(time: String): Int? {
        val match = timeRegex.matchEntire(time.trim()) ?: return null
        val hour = match.groupValues[1].toIntOrNull() ?: return null
        val minute = match.groupValues[2].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null
        return hour * 60 + minute
    }

    fun clampRepeatCount(value: Int): Int = value.coerceIn(MIN_REPEAT_COUNT, MAX_REPEAT_COUNT)

    fun offsetMinutes(offsetIndex: Int): Int = offsetIndex * REPEAT_INTERVAL_MINUTES

    fun seriesKey(habitId: String, time: String, offsetIndex: Int): String =
        "$habitId|$time|$offsetIndex"

    /** 解析提醒序列：非法时间忽略；同一时间点重复条目按最大重复次数合并。 */
    fun seriesOf(config: HabitReminderConfig): List<ReminderSeries> {
        val mergedRepeat = LinkedHashMap<String, Int>()
        val mergedSound = LinkedHashMap<String, Int>()
        for (spec in config.times) {
            val time = spec.time.trim()
            if (parseTimeMinutes(time) == null) continue
            val count = clampRepeatCount(spec.repeatCount)
            val sound = clampRepeatCount(spec.soundRepeatCount)
            val current = mergedRepeat[time]
            if (current == null || count > current) {
                mergedRepeat[time] = count
                mergedSound[time] = sound
            }
        }
        val result = ArrayList<ReminderSeries>()
        for ((time, count) in mergedRepeat) {
            val base = parseTimeMinutes(time) ?: continue
            for (offsetIndex in 0 until count) {
                // 跨日的重复实例（T+5/T+10 落到次日）不安排。
                if (base + offsetMinutes(offsetIndex) >= 24 * 60) continue
                result.add(
                    ReminderSeries(
                        habitId = config.habitId,
                        time = time,
                        offsetIndex = offsetIndex,
                        soundUri = config.soundUri,
                    ),
                )
            }
        }
        return result
    }

    fun requestCodeFor(seriesKey: String): Int {
        val code = seriesKey.hashCode() and 0x7fffffff
        return if (code == 0) REQUEST_CODE_COLLISION_GUARD else code
    }

    /** 习惯提醒通知 ID，避开测试通知 ID 42001。 */
    fun notificationIdFor(seriesKey: String): Int =
        50000 + ((seriesKey.hashCode() and 0x7fffffff) % 100000)

    fun parseDateKey(key: String?): IntArray? {
        if (key == null) return null
        val match = dateRegex.matchEntire(key.trim()) ?: return null
        val year = match.groupValues[1].toIntOrNull() ?: return null
        val month = match.groupValues[2].toIntOrNull() ?: return null
        val day = match.groupValues[3].toIntOrNull() ?: return null
        if (!isValidDate(year, month, day)) return null
        return intArrayOf(year, month, day)
    }

    fun isValidDate(year: Int, month: Int, day: Int): Boolean {
        if (month !in 1..12 || day !in 1..31) return false
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            isLenient = false
            clear()
            set(year, month - 1, day, 0, 0, 0)
        }
        return try {
            cal.timeInMillis
            cal.get(Calendar.YEAR) == year &&
                cal.get(Calendar.MONTH) == month - 1 &&
                cal.get(Calendar.DAY_OF_MONTH) == day
        } catch (_: Exception) {
            false
        }
    }

    private fun utcDayNumber(year: Int, month: Int, day: Int): Long {
        val cal = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            clear()
            set(year, month - 1, day, 0, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }
        return cal.timeInMillis / 86_400_000L
    }

    fun daysBetween(start: IntArray, year: Int, month: Int, day: Int): Long =
        utcDayNumber(year, month, day) - utcDayNumber(start[0], start[1], start[2])

    private fun compareDate(a: IntArray, year: Int, month: Int, day: Int): Int {
        if (a[0] != year) return a[0].compareTo(year)
        if (a[1] != month) return a[1].compareTo(month)
        return a[2].compareTo(day)
    }

    /** Calendar.DAY_OF_WEEK（1=周日…7=周六）转为习惯使用的 1=周一…7=周日。 */
    fun isoWeekday(calendarDayOfWeek: Int): Int =
        if (calendarDayOfWeek == Calendar.SUNDAY) 7 else calendarDayOfWeek - 1

    /** 与 Habit.isScheduledOn 保持同一判定。 */
    fun isScheduledOn(
        config: HabitReminderConfig,
        year: Int,
        month: Int,
        day: Int,
        isoWeekday: Int,
    ): Boolean {
        if (config.scheduleType == "interval") {
            val n = config.intervalDays ?: return false
            if (n < 2 || n > 365) return false
            val start = parseDateKey(config.startDate) ?: return false
            if (compareDate(start, year, month, day) > 0) return false
            val end = parseDateKey(config.endDate)
            if (end != null && compareDate(end, year, month, day) < 0) return false
            return daysBetween(start, year, month, day) % n == 0L
        }
        return config.weekdays.contains(isoWeekday)
    }

    fun fireAtMs(year: Int, month: Int, day: Int, minutesOfDay: Int, zone: TimeZone): Long {
        val cal = Calendar.getInstance(zone).apply {
            clear()
            set(year, month - 1, day, minutesOfDay / 60, minutesOfDay % 60, 0)
            set(Calendar.MILLISECOND, 0)
        }
        return cal.timeInMillis
    }

    fun isSameLocalDay(aMs: Long, bMs: Long, zone: TimeZone): Boolean {
        val a = Calendar.getInstance(zone).apply { timeInMillis = aMs }
        val b = Calendar.getInstance(zone).apply { timeInMillis = bMs }
        return a.get(Calendar.YEAR) == b.get(Calendar.YEAR) &&
            a.get(Calendar.MONTH) == b.get(Calendar.MONTH) &&
            a.get(Calendar.DAY_OF_MONTH) == b.get(Calendar.DAY_OF_MONTH)
    }

    /** 计算某条序列严格晚于 [afterMs] 的下一次触发；没有则返回 null。 */
    fun nextInstance(
        config: HabitReminderConfig,
        time: String,
        offsetIndex: Int,
        afterMs: Long,
        zone: TimeZone,
    ): ReminderInstance? {
        if (offsetIndex < 0 || offsetIndex >= MAX_REPEAT_COUNT) return null
        val base = parseTimeMinutes(time) ?: return null
        val minutesOfDay = base + offsetMinutes(offsetIndex)
        if (minutesOfDay >= 24 * 60) return null

        val afterCal = Calendar.getInstance(zone).apply { timeInMillis = afterMs }
        val startYear = afterCal.get(Calendar.YEAR)
        val startMonth = afterCal.get(Calendar.MONTH)
        val startDay = afterCal.get(Calendar.DAY_OF_MONTH)

        val cursor = Calendar.getInstance(zone).apply {
            clear()
            set(startYear, startMonth, startDay, 12, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }

        for (dayOffset in 0 until MAX_SEARCH_DAYS) {
            if (dayOffset > 0) cursor.add(Calendar.DAY_OF_YEAR, 1)
            if (dayOffset == 0 && config.suppressToday) continue
            val year = cursor.get(Calendar.YEAR)
            val month = cursor.get(Calendar.MONTH) + 1
            val day = cursor.get(Calendar.DAY_OF_MONTH)
            val weekday = isoWeekday(cursor.get(Calendar.DAY_OF_WEEK))
            if (!isScheduledOn(config, year, month, day, weekday)) continue
            val fireAt = fireAtMs(year, month, day, minutesOfDay, zone)
            if (fireAt > afterMs) {
                return ReminderInstance(
                    seriesKey = seriesKey(config.habitId, time, offsetIndex),
                    habitId = config.habitId,
                    habitName = config.habitName,
                    time = time,
                    offsetIndex = offsetIndex,
                    fireAtMs = fireAt,
                    soundUri = config.soundUri,
                )
            }
        }
        return null
    }

    /** 为每个习惯的每条序列计算下一次实例；按序列键去重。 */
    fun nextInstances(
        configs: List<HabitReminderConfig>,
        nowMs: Long,
        zone: TimeZone,
    ): List<ReminderInstance> {
        val result = LinkedHashMap<String, ReminderInstance>()
        for (config in configs) {
            for (series in seriesOf(config)) {
                if (result.containsKey(series.seriesKey)) continue
                val instance = nextInstance(
                    config,
                    series.time,
                    series.offsetIndex,
                    nowMs,
                    zone,
                ) ?: continue
                result[instance.seriesKey] = instance
            }
        }
        return result.values.toList()
    }
}
