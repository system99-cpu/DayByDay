import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/habit_edit_page.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:daily_habit/utils/date_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

Habit _habit({
  String scheduleType = 'weekdays',
  List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
  int? intervalDays,
  String? startDate,
  String? endDate,
  int createdAtMs = 0,
}) =>
    Habit(
      id: 'h1',
      name: '测试习惯',
      iconCodePoint: 0,
      colorValue: 0xFF6C8CFF,
      weekdays: weekdays,
      createdAtMs: createdAtMs > 0
          ? createdAtMs
          : DateTime(2026, 12, 1).millisecondsSinceEpoch,
      updatedAtMs: 0,
      scheduleType: scheduleType,
      intervalDays: intervalDays,
      startDate: startDate,
      endDate: endDate,
    );

void main() {
  group('按星期模式回归', () {
    test('每天、工作日、周末与固定星期行为不变', () {
      final daily = _habit();
      for (var day = 21; day <= 27; day++) {
        expect(daily.isScheduledOn(DateTime(2026, 12, day)), true);
      }
      final workdays = _habit(weekdays: [1, 2, 3, 4, 5]);
      expect(workdays.isScheduledOn(DateTime(2026, 12, 21)), true);
      expect(workdays.isScheduledOn(DateTime(2026, 12, 25)), true);
      expect(workdays.isScheduledOn(DateTime(2026, 12, 26)), false);
      expect(workdays.isScheduledOn(DateTime(2026, 12, 27)), false);

      final weekend = _habit(weekdays: [6, 7]);
      expect(weekend.isScheduledOn(DateTime(2026, 12, 21)), false);
      expect(weekend.isScheduledOn(DateTime(2026, 12, 26)), true);
      expect(weekend.isScheduledOn(DateTime(2026, 12, 27)), true);

      final mwf = _habit(weekdays: [1, 3, 5]);
      expect(mwf.isScheduledOn(DateTime(2026, 12, 21)), true);
      expect(mwf.isScheduledOn(DateTime(2026, 12, 22)), false);
      expect(mwf.isScheduledOn(DateTime(2026, 12, 23)), true);
      expect(mwf.isScheduledOn(DateTime(2026, 12, 25)), true);
      expect(mwf.isScheduledOn(DateTime(2026, 12, 26)), false);
    });

    test('按星期标签保持每天/工作日/周末/每周几', () {
      expect(_habit().scheduleLabel, '每天');
      expect(_habit(weekdays: [1, 2, 3, 4, 5]).scheduleLabel, '工作日');
      expect(_habit(weekdays: [6, 7]).scheduleLabel, '周末');
      expect(_habit(weekdays: [1, 3, 5]).scheduleLabel, '每周一、三、五');
      expect(_habit(weekdays: []).scheduleLabel, '未设置');
      expect(_habit(weekdays: [0]).scheduleLabel, '频率异常');
    });
  });

  group('间隔模式计划日', () {
    test('每隔 2 天：开始日是第 0 个计划日', () {
      final habit = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
      );
      expect(habit.isScheduledOn(DateTime(2026, 12, 20)), false);
      expect(habit.isScheduledOn(DateTime(2026, 12, 21)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 22)), false);
      expect(habit.isScheduledOn(DateTime(2026, 12, 23)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 24)), false);
      expect(habit.isScheduledOn(DateTime(2026, 12, 25)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 29)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 30)), false);
      expect(habit.scheduleLabel, '每隔 2 天');
    });

    test('每隔 3 天跨月跨年', () {
      final habit = _habit(
        scheduleType: 'interval',
        intervalDays: 3,
        startDate: '2026-12-31',
      );
      expect(habit.isScheduledOn(DateTime(2026, 12, 30)), false);
      expect(habit.isScheduledOn(DateTime(2026, 12, 31)), true);
      expect(habit.isScheduledOn(DateTime(2027, 1, 1)), false);
      expect(habit.isScheduledOn(DateTime(2027, 1, 3)), true);
      expect(habit.isScheduledOn(DateTime(2027, 1, 6)), true);
      expect(habit.isScheduledOn(DateTime(2027, 1, 9)), true);
      expect(habit.isScheduledOn(DateTime(2027, 1, 10)), false);
      expect(habit.scheduleLabel, '每隔 3 天');
    });

    test('较大间隔 365 天与闰年', () {
      final habit = _habit(
        scheduleType: 'interval',
        intervalDays: 365,
        startDate: '2024-02-29',
      );
      expect(habit.isScheduledOn(DateTime(2024, 2, 29)), true);
      expect(habit.isScheduledOn(DateTime(2025, 2, 27)), false);
      expect(habit.isScheduledOn(DateTime(2025, 2, 28)), true);
      expect(habit.isScheduledOn(DateTime(2025, 3, 1)), false);
      expect(habit.isScheduledOn(DateTime(2026, 2, 28)), true);
      expect(habit.isScheduledOn(DateTime(2026, 3, 1)), false);
    });

    test('闰年与跨年日历日差（A-07）', () {
      final fromF28 = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2024-02-28',
      );
      expect(fromF28.isScheduledOn(DateTime(2024, 2, 28)), true);
      expect(fromF28.isScheduledOn(DateTime(2024, 2, 29)), false);
      expect(fromF28.isScheduledOn(DateTime(2024, 3, 1)), true);
      expect(fromF28.isScheduledOn(DateTime(2024, 3, 3)), true);

      final fromF29 = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2024-02-29',
      );
      expect(fromF29.isScheduledOn(DateTime(2024, 2, 29)), true);
      expect(fromF29.isScheduledOn(DateTime(2024, 3, 1)), false);
      expect(fromF29.isScheduledOn(DateTime(2024, 3, 2)), true);
      expect(fromF29.isScheduledOn(DateTime(2024, 3, 4)), true);

      final crossYear = _habit(
        scheduleType: 'interval',
        intervalDays: 3,
        startDate: '2023-12-30',
      );
      expect(crossYear.isScheduledOn(DateTime(2023, 12, 30)), true);
      expect(crossYear.isScheduledOn(DateTime(2023, 12, 31)), false);
      expect(crossYear.isScheduledOn(DateTime(2024, 1, 2)), true);
      expect(crossYear.isScheduledOn(DateTime(2024, 1, 5)), true);
      expect(crossYear.isScheduledOn(DateTime(2024, 1, 8)), true);
    });

    test('日差按 UTC 年月日计算且与一天内时间无关', () {
      expect(
        daysBetween(
          DateTime(2026, 12, 21, 23, 59),
          DateTime(2026, 12, 23, 0, 0),
        ),
        2,
      );
      expect(daysBetween(DateTime(2024, 2, 28), DateTime(2024, 3, 1)), 2);
      expect(daysBetween(DateTime(2023, 12, 30), DateTime(2024, 1, 8)), 9);
      expect(
        daysBetween(
          DateTime(2026, 12, 21, 23, 59),
          DateTime(2026, 12, 21, 0, 0),
        ),
        0,
      );
      final habit = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
      );
      expect(habit.isScheduledOn(DateTime(2026, 12, 23, 23, 59)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 23, 0, 0)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 22, 23, 59)), false);
    });

    test('结束日期当天生效，之后不再产生计划日', () {
      final habit = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
        endDate: '2026-12-25',
      );
      expect(habit.isScheduledOn(DateTime(2026, 12, 21)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 23)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 25)), true);
      expect(habit.isScheduledOn(DateTime(2026, 12, 27)), false);
      expect(habit.isScheduledOn(DateTime(2027, 1, 3)), false);
      expect(habit.scheduleLabel, '每隔 2 天 · 至 2026-12-25');

      // 结束日期本身不是周期日时也不产生计划日。
      final notOnCycle = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
        endDate: '2026-12-24',
      );
      expect(notOnCycle.isScheduledOn(DateTime(2026, 12, 23)), true);
      expect(notOnCycle.isScheduledOn(DateTime(2026, 12, 24)), false);
      expect(notOnCycle.isScheduledOn(DateTime(2026, 12, 25)), false);

      // 结束日期等于开始日期：仅开始日当天是计划日。
      final sameDay = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
        endDate: '2026-12-21',
      );
      expect(sameDay.isScheduledOn(DateTime(2026, 12, 21)), true);
      expect(sameDay.isScheduledOn(DateTime(2026, 12, 23)), false);
    });

    test('未来开始日期之前无计划日，到开始日当天才出现', () {
      final habit = _habit(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2027-01-05',
      );
      expect(habit.isScheduledOn(DateTime(2026, 12, 21)), false);
      expect(habit.isScheduledOn(DateTime(2027, 1, 4)), false);
      expect(habit.isScheduledOn(DateTime(2027, 1, 5)), true);
      expect(habit.isScheduledOn(DateTime(2027, 1, 6)), false);
      expect(habit.isScheduledOn(DateTime(2027, 1, 7)), true);
    });

    test('周期字段校验与边界值 2/365', () {
      final base = _habit(weekdays: [1, 3, 5]);
      expect(
        base
            .copyWith(
              scheduleType: 'interval',
              intervalDays: 2,
              startDate: '2026-12-21',
            )
            .validateForSave(),
        isNull,
      );
      expect(
        base
            .copyWith(
              scheduleType: 'interval',
              intervalDays: 365,
              startDate: '2024-02-29',
              endDate: '2024-02-29',
            )
            .validateForSave(),
        isNull,
      );
      for (final bad in [null, 1, 0, -1, 366]) {
        expect(
          base
              .copyWith(
                scheduleType: 'interval',
                intervalDays: bad,
                startDate: '2026-12-21',
              )
              .validateForSave(),
          isNotNull,
          reason: 'N=$bad 应被拒绝',
        );
      }
      expect(
        base
            .copyWith(scheduleType: 'interval', intervalDays: 2)
            .validateForSave(),
        isNotNull,
      );
      expect(
        base
            .copyWith(
              scheduleType: 'interval',
              intervalDays: 2,
              startDate: '2026-02-30',
            )
            .validateForSave(),
        isNotNull,
      );
      expect(
        base
            .copyWith(
              scheduleType: 'interval',
              intervalDays: 2,
              startDate: '2026-12-21',
              endDate: '2026-12-20',
            )
            .validateForSave(),
        isNotNull,
      );
      expect(
        base.copyWith(intervalDays: 2, startDate: '2026-12-21').validateForSave(),
        isNotNull,
      );
      expect(
        base
            .copyWith(
              weekdays: [],
              scheduleType: 'interval',
              intervalDays: 2,
              startDate: '2026-12-21',
            )
            .validateForSave(),
        isNotNull,
      );
    });
  });

  group('仓库统计与连续天数统一使用 isScheduledOn', () {
    test('未来开始日期：今日/月统计/趋势均为 0 或 null，开始日当天才出现', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '未来习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2027-01-05',
      );
      final today = DateTime(2026, 12, 21);
      expect(repo.scheduledCountOn(today), 0);
      expect(repo.doneCountOn(today), 0);
      expect(
        repo.monthSummary(DateTime(2026, 12, 1), today),
        (scheduled: 0, done: 0),
      );
      expect(repo.completionTrend(today), everyElement(isNull));
      expect(repo.currentStreak(habit, today), 0);
      expect(repo.longestStreak(habit, today), 0);

      expect(repo.scheduledCountOn(DateTime(2027, 1, 4)), 0);
      expect(repo.scheduledCountOn(DateTime(2027, 1, 5)), 1);
      expect(repo.scheduledCountOn(DateTime(2027, 1, 6)), 0);
      expect(repo.scheduledCountOn(DateTime(2027, 1, 7)), 1);
      final trend = repo.completionTrend(DateTime(2027, 1, 5));
      expect(trend.last, 0.0);
      expect(trend.take(trend.length - 1), everyElement(isNull));
      await repo.flush();
    });

    test('每隔 2 天打卡：月统计、趋势、当前/最长连续天数一致', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '间隔习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
      );
      await repo.checkIn(habit, DateTime(2026, 12, 21));
      await repo.checkIn(habit, DateTime(2026, 12, 23));
      await repo.checkIn(habit, DateTime(2026, 12, 25));
      await repo.flush();
      final fixed = habit.copyWith(
        createdAtMs: DateTime(2026, 12, 21).millisecondsSinceEpoch,
      );
      final today = DateTime(2026, 12, 25);

      expect(repo.scheduledCountOn(DateTime(2026, 12, 22)), 0);
      expect(repo.doneCountOn(DateTime(2026, 12, 22)), 0);
      expect(repo.scheduledCountOn(today), 1);
      expect(repo.doneCountOn(today), 1);
      expect(
        repo.monthSummary(DateTime(2026, 12, 1), today),
        (scheduled: 3, done: 3),
      );
      expect(repo.completionTrend(today, days: 5),
          [1.0, null, 1.0, null, 1.0]);
      expect(repo.currentStreak(fixed, today), 3);
      expect(repo.longestStreak(fixed, today), 3);
      await repo.flush();
    });

    test('漏打计划日中断；今天未打卡不中断；非计划日打卡不计入且不打断', () async {
      // 漏打 12-23：当前连续只算今天 12-25。
      final missRepo = await openTestRepository();
      final missHabit = await missRepo.addHabit(
        name: '漏打',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
      );
      await missRepo.checkIn(missHabit, DateTime(2026, 12, 21));
      await missRepo.checkIn(missHabit, DateTime(2026, 12, 25));
      final missFixed = missHabit.copyWith(
        createdAtMs: DateTime(2026, 12, 21).millisecondsSinceEpoch,
      );
      expect(missRepo.currentStreak(missFixed, DateTime(2026, 12, 25)), 1);
      expect(missRepo.longestStreak(missFixed, DateTime(2026, 12, 25)), 1);
      await missRepo.flush();

      // 今天未打卡：从昨天回溯，12-21 与 12-23 已打卡 -> 2。
      final notTodayRepo = await openTestRepository();
      final notTodayHabit = await notTodayRepo.addHabit(
        name: '今天未打',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
      );
      await notTodayRepo.checkIn(notTodayHabit, DateTime(2026, 12, 21));
      await notTodayRepo.checkIn(notTodayHabit, DateTime(2026, 12, 23));
      await notTodayRepo.checkIn(notTodayHabit, DateTime(2026, 12, 22));
      final notTodayFixed = notTodayHabit.copyWith(
        createdAtMs: DateTime(2026, 12, 21).millisecondsSinceEpoch,
      );
      expect(
        notTodayRepo.currentStreak(notTodayFixed, DateTime(2026, 12, 25)),
        2,
      );
      expect(
        notTodayRepo.longestStreak(notTodayFixed, DateTime(2026, 12, 25)),
        2,
      );
      expect(
        notTodayRepo.monthSummary(
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 25),
        ),
        (scheduled: 3, done: 2),
      );
      expect(notTodayRepo.scheduledCountOn(DateTime(2026, 12, 22)), 0);
      expect(notTodayRepo.doneCountOn(DateTime(2026, 12, 22)), 0);
      await notTodayRepo.flush();
    });

    test('结束日期之后不再产生计划日，连续天数不增长', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '有结束日',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
        endDate: '2026-12-25',
      );
      await repo.checkIn(habit, DateTime(2026, 12, 21));
      await repo.checkIn(habit, DateTime(2026, 12, 23));
      await repo.checkIn(habit, DateTime(2026, 12, 25));
      await repo.flush();
      final fixed = habit.copyWith(
        createdAtMs: DateTime(2026, 12, 21).millisecondsSinceEpoch,
      );
      final today = DateTime(2026, 12, 31);
      expect(repo.scheduledCountOn(DateTime(2026, 12, 27)), 0);
      expect(repo.doneCountOn(DateTime(2026, 12, 27)), 0);
      expect(
        repo.monthSummary(DateTime(2026, 12, 1), today),
        (scheduled: 3, done: 3),
      );
      // 结束日当天与结束后的连续天数一致：结束后不增长，也不中断最后一段。
      expect(repo.currentStreak(fixed, DateTime(2026, 12, 25)), 3);
      expect(repo.currentStreak(fixed, DateTime(2026, 12, 26)), 3);
      expect(repo.currentStreak(fixed, today), 3);
      expect(repo.longestStreak(fixed, today), 3);
      expect(repo.scheduledCountOn(DateTime(2027, 1, 3)), 0);
      await repo.flush();
    });
  });

  group('修改周期、历史保留与统计重算', () {
    test('非计划日历史打卡保留但不计入完成率/连续天数，修改周期不删历史', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final dao = HabitDao(db.db);
      final habit = await repo.addHabit(
        name: '历史习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final d21 = DateTime(2026, 12, 21);
      final d22 = DateTime(2026, 12, 22);
      final d23 = DateTime(2026, 12, 23);
      final d24 = DateTime(2026, 12, 24);
      await repo.checkIn(habit, d21);
      await repo.checkIn(habit, d22);
      await repo.updateCheckInNote(habit, d22, '保留日志');
      await repo.checkIn(habit, d24);
      await repo.undoCheckIn(habit, d24);
      await repo.flush();
      final before = await dao.loadCheckIns();
      expect(before.length, 3);

      // 每天 -> 每隔 2 天（开始 12-21）：12-22 变成非计划日。
      await repo.updateHabit(habit.copyWith(
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
        endDate: null,
      ));
      final updated = repo.activeHabits.single;
      expect(updated.scheduleType, 'interval');
      expect(updated.intervalDays, 2);
      expect(updated.startDate, '2026-12-21');
      expect(updated.endDate, isNull);

      final after = await dao.loadCheckIns();
      expect(after.length, 3);
      expect(after.map((c) => c.id).toSet(), before.map((c) => c.id).toSet());
      // 逐行核对：ID、日期、备注、tombstone 与完成时间均不被周期修改改变。
      for (final b in before) {
        final a = after.firstWhere((c) => c.id == b.id);
        expect(a.dateKey, b.dateKey);
        expect(a.note, b.note);
        expect(a.deletedAtMs, b.deletedAtMs);
        expect(a.createdAtMs, b.createdAtMs);
        expect(a.completedAtMs, b.completedAtMs);
      }
      final c22 = after.firstWhere((c) => c.dateKey == '2026-12-22');
      expect(c22.deleted, false);
      expect(c22.note, '保留日志');
      final c24 = after.firstWhere((c) => c.dateKey == '2026-12-24');
      expect(c24.deleted, true);
      expect(repo.isChecked(updated, d22), true);

      // 12-22 非计划日：不计 scheduled/done，也不进完成率。
      expect(repo.scheduledCountOn(d22), 0);
      expect(repo.doneCountOn(d22), 0);
      expect(
        repo.monthSummary(DateTime(2026, 12, 1), d23),
        (scheduled: 2, done: 1),
      );
      expect(repo.completionTrend(d23, days: 3), [1.0, null, 0.0]);
      // 今天 12-23 未打：从昨天回溯，12-22 非计划日跳过，12-21 已打 -> 1。
      expect(repo.currentStreak(updated, d23), 1);

      // 修改 N 为 3：历史行不变，计划日与统计立即按新周期重算。
      await repo.updateHabit(updated.copyWith(intervalDays: 3));
      final updated3 = repo.activeHabits.single;
      expect(updated3.intervalDays, 3);
      expect(repo.scheduledCountOn(DateTime(2026, 12, 24)), 1);
      expect(repo.scheduledCountOn(d23), 0);
      expect(
        repo.monthSummary(DateTime(2026, 12, 1), d24),
        (scheduled: 2, done: 1),
      );
      expect((await dao.loadCheckIns()).length, 3);

      // interval -> weekdays：清空间隔字段，历史仍保留，统计按星期重算。
      await repo.updateHabit(updated3.copyWith(
        scheduleType: 'weekdays',
        intervalDays: null,
        startDate: null,
        endDate: null,
      ));
      final back = (await dao.findHabit(habit.id))!;
      expect(back.scheduleType, 'weekdays');
      expect(back.intervalDays, isNull);
      expect(back.startDate, isNull);
      expect(back.endDate, isNull);
      expect(back.weekdays, [1, 2, 3, 4, 5, 6, 7]);
      expect((await dao.loadCheckIns()).length, 3);
      expect(
        repo.monthSummary(DateTime(2026, 12, 1), d23),
        (scheduled: 23, done: 2),
      );
      await repo.flush();
    });

    test('修改周期后最长连续天数按新周期重算且不拼接新旧周期', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '重算连续',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      for (final day in [21, 22, 23, 25]) {
        await repo.checkIn(habit, DateTime(2026, 12, day));
      }
      await repo.flush();
      final today = DateTime(2026, 12, 25);
      final fixedCreated = DateTime(2026, 12, 21).millisecondsSinceEpoch;
      final daily = habit.copyWith(createdAtMs: fixedCreated);
      expect(repo.longestStreak(daily, today), 3);

      // 改为每隔 3 天（开始 12-21）：计划日为 21、24、27。
      // 21 已打；22/23/25 成为非计划日，24 漏打 => 最长 1，不能拼接旧的 21-23。
      await repo.updateHabit(habit.copyWith(
        scheduleType: 'interval',
        intervalDays: 3,
        startDate: '2026-12-21',
        endDate: null,
      ));
      final every3 =
          repo.activeHabits.single.copyWith(createdAtMs: fixedCreated);
      expect(repo.longestStreak(every3, today), 1);
      // 12-24 是新周期计划日但未打卡，当前连续在到达 12-21 前即中断为 0。
      expect(repo.currentStreak(every3, today), 0);
      expect(repo.doneCountOn(DateTime(2026, 12, 22)), 0);

      // 改为每隔 2 天（开始 12-21）：计划日为 21、23、25。
      // 三日均有打卡 => 最长 3；12-22 旧打卡为非计划日不进统计。
      await repo.updateHabit(every3.copyWith(intervalDays: 2));
      final every2 =
          repo.activeHabits.single.copyWith(createdAtMs: fixedCreated);
      expect(repo.longestStreak(every2, today), 3);
      expect(repo.currentStreak(every2, today), 3);
      expect(
        repo.monthSummary(DateTime(2026, 12, 1), today),
        (scheduled: 3, done: 3),
      );
      expect(repo.scheduledCountOn(DateTime(2026, 12, 22)), 0);
      expect(repo.doneCountOn(DateTime(2026, 12, 22)), 0);
      await repo.flush();
    });

    test('多个习惯下今日/日历/月统计/趋势与 isScheduledOn 口径一致', () async {
      final repo = await openTestRepository();
      final weekly = await repo.addHabit(
        name: '周一三五',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 3, 5],
      );
      final interval = await repo.addHabit(
        name: '间隔 2 天',
        icon: Icons.star,
        color: Colors.green,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
      );
      await repo.checkIn(weekly, DateTime(2026, 12, 21));
      await repo.checkIn(weekly, DateTime(2026, 12, 23));
      await repo.checkIn(interval, DateTime(2026, 12, 21));
      await repo.checkIn(interval, DateTime(2026, 12, 23));
      await repo.checkIn(interval, DateTime(2026, 12, 22)); // 非计划日历史打卡
      await repo.flush();

      final from = DateTime(2026, 12, 1);
      final to = DateTime(2027, 1, 31);
      var cursor = from;
      while (!cursor.isAfter(to)) {
        final habits = repo.activeHabits;
        final expectedScheduled =
            habits.where((h) => h.isScheduledOn(cursor)).length;
        final expectedDone = habits
            .where((h) => h.isScheduledOn(cursor) && repo.isChecked(h, cursor))
            .length;
        expect(repo.scheduledCountOn(cursor), expectedScheduled,
            reason: 'scheduled $cursor');
        expect(repo.doneCountOn(cursor), expectedDone, reason: 'done $cursor');
        cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
      }
      expect(repo.scheduledCountOn(DateTime(2026, 12, 22)), 0);
      expect(repo.doneCountOn(DateTime(2026, 12, 22)), 0);

      // 月统计 = 每日 scheduledCountOn/doneCountOn 之和（截止今天）。
      final today = DateTime(2027, 1, 15);
      for (final month in [DateTime(2026, 12, 1), DateTime(2027, 1, 1)]) {
        var scheduled = 0;
        var done = 0;
        for (final day in daysOfMonth(month)) {
          if (day.isAfter(today)) break;
          scheduled += repo.scheduledCountOn(day);
          done += repo.doneCountOn(day);
        }
        expect(repo.monthSummary(month, today),
            (scheduled: scheduled, done: done),
            reason: 'month $month');
      }

      // 近 14 天趋势与 scheduledCountOn/doneCountOn 一致。
      final trend = repo.completionTrend(today, days: 14);
      for (var i = 0; i < 14; i++) {
        final day = DateTime(today.year, today.month, today.day - (13 - i));
        final scheduled = repo.scheduledCountOn(day);
        final expected =
            scheduled == 0 ? null : repo.doneCountOn(day) / scheduled;
        expect(trend[i], expected, reason: 'trend $day');
      }
      await repo.flush();
    });
  });

  group('习惯编辑页周期配置', () {
    Future<void> openEditor(
      WidgetTester tester,
      HabitRepository repo,
      Habit habit,
    ) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => HabitEditPage(habit: habit),
                      ),
                    ),
                    child: const Text('打开编辑'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开编辑'));
      await tester.pumpAndSettle();
    }

    testWidgets('编辑为每隔 N 天保存：写入周期字段、保留历史并提示重算', (tester) async {
      late AppDatabase db;
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        db = await openTestDatabase();
        repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
        await repo.load();
        habit = await repo.addHabit(
          name: '习惯',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5],
        );
        await repo.checkIn(habit, DateTime(2026, 12, 21));
        await repo.flush();
      });

      await openEditor(tester, repo, habit);
      await tester.tap(find.byKey(const ValueKey('schedule-mode-interval')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('interval-editor')), findsOneWidget);
      expect(
        find.text('开始日期：${dateKey(dateOnly(DateTime.now()))}'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('interval-days-field')),
        '3',
      );
      await tester.pump();
      await tester.dragUntilVisible(
        find.text('保存'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pump();
      await tester.runAsync(() async {
        await repo.flush();
      });
      await tester.pumpAndSettle();

      late Habit? updated;
      late int checkInCount;
      await tester.runAsync(() async {
        final dao = HabitDao(db.db);
        updated = await dao.findHabit(habit.id);
        checkInCount = (await dao.loadCheckIns()).length;
      });
      expect(updated!.scheduleType, 'interval');
      expect(updated!.intervalDays, 3);
      expect(updated!.startDate, dateKey(dateOnly(DateTime.now())));
      expect(updated!.endDate, isNull);
      expect(updated!.weekdays, [1, 2, 3, 4, 5]);
      expect(checkInCount, 1);
      expect(
        find.text('周期已更新；历史打卡已保留，完成率与连续天数将按新周期重新计算。'),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        await repo.flush();
      });
    });

    testWidgets('间隔天数非法时阻止保存并提示', (tester) async {
      late AppDatabase db;
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        db = await openTestDatabase();
        repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
        await repo.load();
        habit = await repo.addHabit(
          name: '习惯',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
      });
      await openEditor(tester, repo, habit);
      await tester.tap(find.byKey(const ValueKey('schedule-mode-interval')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('interval-days-field')),
        '1',
      );
      await tester.pump();
      await tester.dragUntilVisible(
        find.text('保存'),
        find.byType(ListView),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(find.text('周期天数需在 2–365 之间；每天请选择按星期'), findsOneWidget);
      late Habit? stored;
      await tester.runAsync(() async {
        stored = await HabitDao(db.db).findHabit(habit.id);
      });
      expect(stored!.scheduleType, 'weekdays');
      expect(stored!.intervalDays, isNull);
      await tester.runAsync(() async {
        await repo.flush();
      });
    });
  });
}
