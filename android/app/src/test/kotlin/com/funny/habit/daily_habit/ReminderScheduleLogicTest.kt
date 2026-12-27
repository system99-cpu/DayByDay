package com.funny.habit.daily_habit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

/**
 * 定时提醒排期逻辑测试：单次与重复、多时间点、计划日、达标取消、
 * 撤销后只恢复未来提醒、过期不补发、修改/删除、重启恢复、多习惯互不干扰。
 */
class ReminderScheduleLogicTest {
    private val zone: TimeZone = TimeZone.getTimeZone("Asia/Shanghai")

    private fun ms(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
        zone: TimeZone = this.zone,
    ): Long = Calendar.getInstance(zone).apply {
        clear()
        set(year, month - 1, day, hour, minute, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    private fun config(
        id: String = "h1",
        name: String = "阅读",
        weekdays: List<Int> = listOf(1, 2, 3, 4, 5, 6, 7),
        times: List<ReminderTimeSpec> = listOf(ReminderTimeSpec("08:00", 1)),
        suppressToday: Boolean = false,
        scheduleType: String = "weekdays",
        intervalDays: Int? = null,
        startDate: String? = null,
        endDate: String? = null,
        soundUri: String? = null,
    ) = HabitReminderConfig(
        habitId = id,
        habitName = name,
        scheduleType = scheduleType,
        weekdays = weekdays,
        intervalDays = intervalDays,
        startDate = startDate,
        endDate = endDate,
        times = times,
        soundUri = soundUri,
        suppressToday = suppressToday,
    )

    private fun next(
        cfg: HabitReminderConfig,
        time: String = "08:00",
        offsetIndex: Int = 0,
        afterMs: Long,
        zone: TimeZone = this.zone,
    ) = ReminderScheduleLogic.nextInstance(cfg, time, offsetIndex, afterMs, zone)

    // 2026-12-28 是周一。
    @Test
    fun singleReminderFiresOnceAtScheduledTime() {
        val cfg = config(times = listOf(ReminderTimeSpec("08:00", 1)))
        val instance = next(cfg, afterMs = ms(2026, 12, 28, 7, 0))!!
        assertEquals(ms(2026, 12, 28, 8, 0), instance.fireAtMs)
        // 触发后不再有同一天的第二个实例。
        val after = next(cfg, afterMs = instance.fireAtMs)!!
        assertEquals(ms(2026, 12, 29, 8, 0), after.fireAtMs)
        assertEquals(1, ReminderScheduleLogic.seriesOf(cfg).size)
    }

    @Test
    fun repeatTwoFiresAtTAndTPlusFive() {
        val cfg = config(times = listOf(ReminderTimeSpec("08:00", 2)))
        val series = ReminderScheduleLogic.seriesOf(cfg)
        assertEquals(2, series.size)
        val t0 = next(cfg, offsetIndex = 0, afterMs = ms(2026, 12, 28, 7, 0))!!
        val t1 = next(cfg, offsetIndex = 1, afterMs = ms(2026, 12, 28, 7, 0))!!
        assertEquals(ms(2026, 12, 28, 8, 0), t0.fireAtMs)
        assertEquals(ms(2026, 12, 28, 8, 5), t1.fireAtMs)
        // T+5 之后只安排到下一天同一偏移。
        val nextT1 = next(cfg, offsetIndex = 1, afterMs = t1.fireAtMs)!!
        assertEquals(ms(2026, 12, 29, 8, 5), nextT1.fireAtMs)
    }

    @Test
    fun repeatThreeFiresAtTPlusFiveAndTen() {
        val cfg = config(times = listOf(ReminderTimeSpec("20:00", 3)))
        val base = ms(2026, 12, 28, 19, 0)
        assertEquals(3, ReminderScheduleLogic.seriesOf(cfg).size)
        assertEquals(ms(2026, 12, 28, 20, 0), next(cfg, "20:00", 0, base)!!.fireAtMs)
        assertEquals(ms(2026, 12, 28, 20, 5), next(cfg, "20:00", 1, base)!!.fireAtMs)
        assertEquals(ms(2026, 12, 28, 20, 10), next(cfg, "20:00", 2, base)!!.fireAtMs)
    }

    @Test
    fun repeatCountIsClampedToOneThroughThree() {
        assertEquals(1, ReminderScheduleLogic.clampRepeatCount(0))
        assertEquals(1, ReminderScheduleLogic.clampRepeatCount(-3))
        assertEquals(3, ReminderScheduleLogic.clampRepeatCount(9))
        val cfg = config(times = listOf(ReminderTimeSpec("08:00", 5)))
        assertEquals(3, ReminderScheduleLogic.seriesOf(cfg).size)
    }

    @Test
    fun multipleReminderTimesAreIndependent() {
        val cfg = config(
            times = listOf(
                ReminderTimeSpec("08:00", 1),
                ReminderTimeSpec("20:00", 3),
            ),
        )
        val now = ms(2026, 12, 28, 7, 0)
        val instances = ReminderScheduleLogic.nextInstances(listOf(cfg), now, zone)
        assertEquals(4, instances.size)
        val fireTimes = instances.map { it.fireAtMs }.sorted()
        assertEquals(
            listOf(
                ms(2026, 12, 28, 8, 0),
                ms(2026, 12, 28, 20, 0),
                ms(2026, 12, 28, 20, 5),
                ms(2026, 12, 28, 20, 10),
            ),
            fireTimes,
        )
        // 08:00 已过：今天只保留 20:00 的三次；08:00 序列下一次直接到明天 08:00。
        val afternoon = ReminderScheduleLogic.nextInstances(
            listOf(cfg),
            ms(2026, 12, 28, 9, 0),
            zone,
        )
        assertEquals(
            listOf(
                ms(2026, 12, 28, 20, 0),
                ms(2026, 12, 28, 20, 5),
                ms(2026, 12, 28, 20, 10),
                ms(2026, 12, 29, 8, 0),
            ),
            afternoon.map { it.fireAtMs }.sorted(),
        )
    }

    @Test
    fun onlyFiresOnScheduledWeekdays() {
        // 只在周一、周三、周五提醒；2026-12-28 周一。
        val cfg = config(weekdays = listOf(1, 3, 5), times = listOf(ReminderTimeSpec("08:00", 1)))
        assertEquals(
            ms(2026, 12, 28, 8, 0),
            next(cfg, afterMs = ms(2026, 12, 28, 7, 0))!!.fireAtMs,
        )
        // 周一 08:00 之后下一次是周三。
        assertEquals(
            ms(2026, 12, 30, 8, 0),
            next(cfg, afterMs = ms(2026, 12, 28, 8, 0))!!.fireAtMs,
        )
        // 周三之后是周五。
        assertEquals(
            ms(2027, 1, 1, 8, 0),
            next(cfg, afterMs = ms(2026, 12, 30, 8, 0))!!.fireAtMs,
        )
        // 周五之后是下周一。
        assertEquals(
            ms(2027, 1, 4, 8, 0),
            next(cfg, afterMs = ms(2027, 1, 1, 8, 0))!!.fireAtMs,
        )
    }

    @Test
    fun intervalScheduleRespectsStartEndAndCycle() {
        val cfg = config(
            scheduleType = "interval",
            weekdays = listOf(1),
            intervalDays = 3,
            startDate = "2026-12-28",
            endDate = "2027-01-05",
            times = listOf(ReminderTimeSpec("08:00", 1)),
        )
        // 12-28 开始，每 3 天：12-28、12-31、01-03；01-06 超出结束日期。
        assertEquals(ms(2026, 12, 28, 8, 0), next(cfg, afterMs = ms(2026, 12, 27, 12, 0))!!.fireAtMs)
        assertEquals(ms(2026, 12, 31, 8, 0), next(cfg, afterMs = ms(2026, 12, 28, 9, 0))!!.fireAtMs)
        assertEquals(ms(2027, 1, 3, 8, 0), next(cfg, afterMs = ms(2026, 12, 31, 9, 0))!!.fireAtMs)
        assertNull(next(cfg, afterMs = ms(2027, 1, 3, 9, 0)))
        // 开始日期之前：第一次提醒是开始日 12-28 08:00。
        assertEquals(ms(2026, 12, 28, 8, 0), next(cfg, afterMs = ms(2026, 12, 20, 0, 0))!!.fireAtMs)
    }

    @Test
    fun noCrossDayRepeat() {
        // 23:57 三次：T=23:57；T+5=00:02 跨日，丢弃；T+10 跨日，丢弃。
        val cfg = config(times = listOf(ReminderTimeSpec("23:57", 3)))
        val series = ReminderScheduleLogic.seriesOf(cfg)
        assertEquals(1, series.size)
        assertEquals(0, series.first().offsetIndex)
        // 23:55 两次：23:55、00:00 跨日 -> 只保留第一次。
        assertEquals(
            1,
            ReminderScheduleLogic.seriesOf(config(times = listOf(ReminderTimeSpec("23:55", 2)))).size,
        )
        // 23:54 三次：23:54、23:59、00:04 -> 保留前两次。
        assertEquals(
            2,
            ReminderScheduleLogic.seriesOf(config(times = listOf(ReminderTimeSpec("23:54", 3)))).size,
        )
    }

    @Test
    fun pastInstancesAreNotFiredLate() {
        val cfg = config(times = listOf(ReminderTimeSpec("08:00", 3)))
        // 现在 08:12：08:00、08:05、08:10 都已过期，不补发，直接是明天 08:00。
        val instances = ReminderScheduleLogic.nextInstances(
            listOf(cfg),
            ms(2026, 12, 28, 8, 12),
            zone,
        )
        assertTrue(instances.all { it.fireAtMs > ms(2026, 12, 28, 8, 12) })
        assertEquals(
            listOf(
                ms(2026, 12, 29, 8, 0),
                ms(2026, 12, 29, 8, 5),
                ms(2026, 12, 29, 8, 10),
            ),
            instances.map { it.fireAtMs }.sorted(),
        )
    }

    @Test
    fun reachingTargetTodayCancelsRemainingRemindersToday() {
        val cfg = config(times = listOf(ReminderTimeSpec("08:00", 3)), suppressToday = true)
        // 07:30 已达标：今天 08:00/08:05/08:10 全部取消，下一次是明天。
        val instances = ReminderScheduleLogic.nextInstances(
            listOf(cfg),
            ms(2026, 12, 28, 7, 30),
            zone,
        )
        assertEquals(
            listOf(
                ms(2026, 12, 29, 8, 0),
                ms(2026, 12, 29, 8, 5),
                ms(2026, 12, 29, 8, 10),
            ),
            instances.map { it.fireAtMs }.sorted(),
        )
    }

    @Test
    fun undoAfterTargetReschedulesOnlyFutureRemindersToday() {
        val times = listOf(ReminderTimeSpec("08:00", 3))
        // 达标时取消了今天全部；08:06 撤销后，只剩 08:10 尚未到期。
        val undone = config(times = times, suppressToday = false)
        val instances = ReminderScheduleLogic.nextInstances(
            listOf(undone),
            ms(2026, 12, 28, 8, 6),
            zone,
        )
        // 每条序列只保留一次：08:10 序列是今天 08:10；08:00、08:05 序列已过期，排到明天。
        assertEquals(
            listOf(
                ms(2026, 12, 28, 8, 10),
                ms(2026, 12, 29, 8, 0),
                ms(2026, 12, 29, 8, 5),
            ),
            instances.map { it.fireAtMs }.sorted(),
        )
        // 08:11 撤销：今天全部过期，只安排明天。
        val late = ReminderScheduleLogic.nextInstances(
            listOf(undone),
            ms(2026, 12, 28, 8, 11),
            zone,
        )
        assertTrue(late.all { it.fireAtMs >= ms(2026, 12, 29, 8, 0) })
        // 撤销后再次达标：配置切回 suppressToday=true，今天再次全部取消。
        val reDone = ReminderScheduleLogic.nextInstances(
            listOf(config(times = times, suppressToday = true)),
            ms(2026, 12, 28, 8, 7),
            zone,
        )
        assertTrue(reDone.all { it.fireAtMs >= ms(2026, 12, 29, 8, 0) })
    }

    @Test
    fun modifyingReminderTimeOrScheduleReplacesOldSeries() {
        val original = config(times = listOf(ReminderTimeSpec("08:00", 2)))
        val oldKeys = ReminderScheduleLogic.nextInstances(
            listOf(original),
            ms(2026, 12, 28, 7, 0),
            zone,
        ).map { it.seriesKey }.toSet()
        // 修改时间与重复次数。
        val edited = config(times = listOf(ReminderTimeSpec("09:00", 3)))
        val newInstances = ReminderScheduleLogic.nextInstances(
            listOf(edited),
            ms(2026, 12, 28, 7, 0),
            zone,
        )
        val newKeys = newInstances.map { it.seriesKey }.toSet()
        assertTrue((oldKeys intersect newKeys).isEmpty())
        assertEquals(
            listOf(
                ms(2026, 12, 28, 9, 0),
                ms(2026, 12, 28, 9, 5),
                ms(2026, 12, 28, 9, 10),
            ),
            newInstances.map { it.fireAtMs }.sorted(),
        )
        // 删除习惯（配置从快照移除）：没有任何实例。
        assertTrue(ReminderScheduleLogic.nextInstances(emptyList(), ms(2026, 12, 28, 7, 0), zone).isEmpty())
        // 归档：Flutter 不推送该习惯，等价于移除。
    }

    @Test
    fun seriesKeysAreStableAcrossRestart() {
        val cfg = config(id = "habit-a", times = listOf(ReminderTimeSpec("08:00", 3)))
        val before = ReminderScheduleLogic.nextInstances(listOf(cfg), ms(2026, 12, 28, 7, 0), zone)
        // 模拟重启：同一快照再次计算，序列键、请求码、通知 ID 保持一致。
        val after = ReminderScheduleLogic.nextInstances(listOf(cfg), ms(2026, 12, 28, 7, 0), zone)
        assertEquals(before.map { it.seriesKey }, after.map { it.seriesKey })
        assertEquals(
            before.map { ReminderScheduleLogic.requestCodeFor(it.seriesKey) },
            after.map { ReminderScheduleLogic.requestCodeFor(it.seriesKey) },
        )
        assertEquals(
            before.map { ReminderScheduleLogic.notificationIdFor(it.seriesKey) },
            after.map { ReminderScheduleLogic.notificationIdFor(it.seriesKey) },
        )
        // 重启后时间已过，重新计算下一次仍然有效。
        val afterBoot = ReminderScheduleLogic.nextInstances(listOf(cfg), ms(2026, 12, 29, 0, 0), zone)
        assertEquals(3, afterBoot.size)
        assertEquals(ms(2026, 12, 29, 8, 0), afterBoot.minOf { it.fireAtMs })
    }

    @Test
    fun multipleHabitsDoNotInterfere() {
        val a = config(id = "a", name = "阅读", times = listOf(ReminderTimeSpec("08:00", 2)))
        val b = config(id = "b", name = "运动", times = listOf(ReminderTimeSpec("08:00", 1), ReminderTimeSpec("21:00", 1)))
        val c = config(id = "c", name = "喝水", weekdays = listOf(3), times = listOf(ReminderTimeSpec("08:00", 3)))
        val instances = ReminderScheduleLogic.nextInstances(
            listOf(a, b, c),
            ms(2026, 12, 28, 7, 0),
            zone,
        )
        // a: 08:00 08:05；b: 08:00 21:00；c: 周三 08:00/08:05/08:10。
        assertEquals(7, instances.size)
        assertEquals(7, instances.map { it.seriesKey }.toSet().size)
        assertEquals(7, instances.map { ReminderScheduleLogic.requestCodeFor(it.seriesKey) }.size)
        assertEquals("阅读", instances.first { it.habitId == "a" }.habitName)
        assertEquals("运动", instances.first { it.habitId == "b" }.habitName)
        assertEquals(
            ms(2026, 12, 30, 8, 0),
            instances.filter { it.habitId == "c" }.minOf { it.fireAtMs },
        )
        // 达标 a 不影响 b、c。
        val onlyASuppressed = ReminderScheduleLogic.nextInstances(
            listOf(a.copy(suppressToday = true), b, c),
            ms(2026, 12, 28, 7, 0),
            zone,
        )
        assertEquals(
            ms(2026, 12, 29, 8, 0),
            onlyASuppressed.filter { it.habitId == "a" }.minOf { it.fireAtMs },
        )
        assertEquals(
            ms(2026, 12, 28, 8, 0),
            onlyASuppressed.filter { it.habitId == "b" }.minOf { it.fireAtMs },
        )
        // a 明天 2 条 + b 今天 2 条 + c 周三 3 条 = 7 条。
        assertEquals(7, onlyASuppressed.size)
    }

    @Test
    fun timezoneChangeRecomputesLocalWallClock() {
        // 同一快照在上海时区是 12-28 08:00；切到 UTC 后仍是当地 08:00。
        val cfg = config(times = listOf(ReminderTimeSpec("08:00", 1)))
        val shanghai = TimeZone.getTimeZone("Asia/Shanghai")
        val utc = TimeZone.getTimeZone("UTC")
        val after = ms(2026, 12, 28, 0, 0, utc) // 上海 08:00
        val inShanghai = ReminderScheduleLogic.nextInstances(listOf(cfg), after, shanghai).single()
        val inUtc = ReminderScheduleLogic.nextInstances(listOf(cfg), after, utc).single()
        assertEquals(ms(2026, 12, 29, 8, 0, shanghai), inShanghai.fireAtMs)
        assertEquals(ms(2026, 12, 28, 8, 0, utc), inUtc.fireAtMs)
    }

    @Test
    fun daylightSavingZoneStillUsesLocalWallClock() {
        val ny = TimeZone.getTimeZone("America/New_York")
        val cfg = config(times = listOf(ReminderTimeSpec("08:00", 1)))
        // 2027-03-14 美国夏令时开始；3-13 与 3-14 都应是当地 08:00。
        val i1 = ReminderScheduleLogic.nextInstance(cfg, "08:00", 0, ms(2027, 3, 13, 7, 0, ny), ny)!!
        val i2 = ReminderScheduleLogic.nextInstance(cfg, "08:00", 0, i1.fireAtMs, ny)!!
        assertEquals(ms(2027, 3, 13, 8, 0, ny), i1.fireAtMs)
        assertEquals(ms(2027, 3, 14, 8, 0, ny), i2.fireAtMs)
    }

    @Test
    fun invalidInputsAreIgnoredSafely() {
        assertNull(ReminderScheduleLogic.parseTimeMinutes("24:00"))
        assertNull(ReminderScheduleLogic.parseTimeMinutes("8:00"))
        assertNull(ReminderScheduleLogic.parseTimeMinutes("08:60"))
        assertEquals(480, ReminderScheduleLogic.parseTimeMinutes("08:00"))
        assertNull(ReminderScheduleLogic.parseDateKey("2026-02-30"))
        assertNotNull(ReminderScheduleLogic.parseDateKey("2026-02-28"))
        val cfg = config(
            times = listOf(
                ReminderTimeSpec("bad", 3),
                ReminderTimeSpec("07:30", 1),
            ),
        )
        val series = ReminderScheduleLogic.seriesOf(cfg)
        assertEquals(1, series.size)
        assertEquals("h1|07:30|0", series.single().seriesKey)
        // 无有效时间/无计划日的配置不产生实例。
        assertTrue(ReminderScheduleLogic.nextInstances(listOf(config(weekdays = emptyList())), ms(2026, 12, 28, 7, 0), zone).isEmpty())
    }

    @Test
    fun duplicateTimeEntriesMergeByMaxRepeat() {
        val cfg = config(
            times = listOf(
                ReminderTimeSpec("08:00", 1),
                ReminderTimeSpec("08:00", 3),
            ),
        )
        assertEquals(3, ReminderScheduleLogic.seriesOf(cfg).size)
        assertEquals(3, ReminderScheduleLogic.nextInstances(listOf(cfg), ms(2026, 12, 28, 7, 0), zone).size)
    }

    @Test
    fun sameLocalDayDetection() {
        assertTrue(ReminderScheduleLogic.isSameLocalDay(ms(2026, 12, 28, 0, 0), ms(2026, 12, 28, 23, 59), zone))
        assertFalse(ReminderScheduleLogic.isSameLocalDay(ms(2026, 12, 28, 23, 59), ms(2026, 12, 29, 0, 0), zone))
    }
}
