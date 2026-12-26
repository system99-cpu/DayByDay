import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' show DatabaseException;

import 'test_utils.dart';

Future<({HabitRepository repo, HabitDao dao, AppDatabase db})> _open() async {
  final db = await openTestDatabase();
  final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
  await repo.load();
  return (repo: repo, dao: HabitDao(db.db), db: db);
}

void main() {
  group('回收站数据安全', () {
    test('软删除仅设置 deleted_at，保留打卡与目标历史', () async {
      final s = await _open();
      final habit = await s.repo.addHabit(
        name: '测试习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        dailyTarget: 2,
      );
      final day = DateTime(2026, 12, 21);
      await s.repo.checkIn(habit, day);
      await s.repo.checkIn(habit, day);
      await s.repo.flush();

      final beforeCheckIns = (await s.dao.loadCheckIns())
          .where((c) => c.habitId == habit.id)
          .length;
      final beforeHistories = (await s.dao.loadTargetHistory())
          .where((h) => h.habitId == habit.id)
          .length;
      expect(beforeCheckIns, 2);
      expect(beforeHistories, greaterThan(0));

      await s.repo.deleteHabit(habit.id);
      await s.repo.flush();

      expect(s.repo.activeHabits, isEmpty);
      expect(s.repo.deletedHabits.length, 1);
      expect(s.repo.deletedHabits.single.deletedAtMs, isNotNull);

      final storedHabit = (await s.dao.loadHabits())
          .firstWhere((h) => h.id == habit.id);
      expect(storedHabit.deleted, isTrue);
      expect(storedHabit.deletedAtMs, isNotNull);

      final afterCheckIns = (await s.dao.loadCheckIns())
          .where((c) => c.habitId == habit.id)
          .length;
      final afterHistories = (await s.dao.loadTargetHistory())
          .where((h) => h.habitId == habit.id)
          .length;
      expect(afterCheckIns, beforeCheckIns);
      expect(afterHistories, beforeHistories);
      // 打卡记录本身未被标记删除
      final rows = await s.dao.loadCheckIns();
      expect(
        rows.where((c) => c.habitId == habit.id).every((c) => !c.deleted),
        isTrue,
      );
    });

    test('已删除习惯不计入活跃列表与当日统计', () async {
      final s = await _open();
      final habit = await s.repo.addHabit(
        name: '测试习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await s.repo.checkIn(habit, day);
      await s.repo.flush();

      await s.repo.deleteHabit(habit.id);
      await s.repo.flush();

      expect(s.repo.activeHabits, isEmpty);
      expect(s.repo.scheduledCountOn(day), 0);
      expect(s.repo.doneCountOn(day), 0);
      expect(s.repo.allCheckInRecords().where((r) => r.habitId == habit.id), isEmpty);
    });

    test('恢复仅清除删除标记，打卡与目标历史完整', () async {
      final s = await _open();
      final habit = await s.repo.addHabit(
        name: '恢复测试',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        dailyTarget: 2,
      );
      final day = DateTime(2026, 12, 21);
      await s.repo.checkIn(habit, day);
      await s.repo.checkIn(habit, day);
      await s.repo.flush();

      await s.repo.deleteHabit(habit.id);
      await s.repo.flush();
      await s.repo.restoreHabit(habit.id);
      await s.repo.flush();

      expect(s.repo.deletedHabits, isEmpty);
      expect(s.repo.activeHabits.length, 1);
      final restored = s.repo.activeHabits.single;
      expect(restored.deletedAtMs, isNull);
      expect(restored.name, '恢复测试');
      expect(s.repo.isChecked(restored, day), isTrue);
      expect(s.repo.checkInCount(restored, day), 2);
      expect(s.repo.checkInsForHabit(restored.id).length, 2);
      expect(s.repo.targetFor(restored, day), 2);
    });

    test('永久删除在同一事务内清理习惯及关联数据', () async {
      final s = await _open();
      final habit = await s.repo.addHabit(
        name: '永久删除测试',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await s.repo.checkIn(habit, day);
      await s.repo.flush();

      await s.repo.deleteHabit(habit.id);
      await s.repo.flush();
      await s.repo.permanentlyDeleteHabit(habit.id);
      await s.repo.flush();

      expect(s.repo.deletedHabits, isEmpty);
      expect(s.repo.activeHabits, isEmpty);
      expect(await s.dao.loadHabits().then((l) => l.where((h) => h.id == habit.id)), isEmpty);
      expect(
        (await s.dao.loadCheckIns()).where((c) => c.habitId == habit.id),
        isEmpty,
      );
      expect(
        (await s.dao.loadTargetHistory()).where((h) => h.habitId == habit.id),
        isEmpty,
      );
    });

    test('永久删除失败时事务回滚且内存不变', () async {
      final s = await _open();
      final habit = await s.repo.addHabit(
        name: '回滚测试',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await s.repo.checkIn(habit, day);
      await s.repo.flush();

      await s.repo.deleteHabit(habit.id);
      await s.repo.flush();

      final beforeHabits = (await s.dao.loadHabits()).length;
      final beforeCheckIns = (await s.dao.loadCheckIns())
          .where((c) => c.habitId == habit.id)
          .length;
      final beforeHistories = (await s.dao.loadTargetHistory())
          .where((h) => h.habitId == habit.id)
          .length;

      await s.dao.db.execute('''
        CREATE TRIGGER fail_permanent_delete BEFORE DELETE ON habits
        BEGIN
          SELECT RAISE(ABORT, 'simulated failure');
        END
      ''');

      await expectLater(
        s.repo.permanentlyDeleteHabit(habit.id),
        throwsA(isA<DatabaseException>()),
      );

      await s.dao.db.execute('DROP TRIGGER fail_permanent_delete');

      expect(s.repo.deletedHabits.length, 1);
      expect((await s.dao.loadHabits()).length, beforeHabits);
      expect(
        (await s.dao.loadCheckIns())
            .where((c) => c.habitId == habit.id)
            .length,
        beforeCheckIns,
      );
      expect(
        (await s.dao.loadTargetHistory())
            .where((h) => h.habitId == habit.id)
            .length,
        beforeHistories,
      );
    });

    test('备份往返保留回收站习惯及其关联数据', () async {
      final s = await _open();
      final habit = await s.repo.addHabit(
        name: '备份回收站',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await s.repo.checkIn(habit, day);
      await s.repo.flush();
      await s.repo.deleteHabit(habit.id);
      await s.repo.flush();

      final beforeCheckIns = (await s.dao.loadCheckIns())
          .where((c) => c.habitId == habit.id)
          .length;
      final beforeHistories = (await s.dao.loadTargetHistory())
          .where((h) => h.habitId == habit.id)
          .length;

      final backup = await s.repo.exportBackup();

      final db2 = await openTestDatabase();
      final repo2 = HabitRepository(db2, legacy: FakeLegacyPrefs(null));
      await repo2.load();
      await repo2.restoreFromBackup(backup);
      await repo2.flush();

      expect(repo2.deletedHabits.length, 1);
      expect(repo2.deletedHabits.single.name, '备份回收站');
      expect(repo2.activeHabits, isEmpty);

      final dao2 = HabitDao(db2.db);
      expect(
        (await dao2.loadCheckIns()).where((c) => c.habitId == habit.id).length,
        beforeCheckIns,
      );
      expect(
        (await dao2.loadTargetHistory())
            .where((h) => h.habitId == habit.id)
            .length,
        beforeHistories,
      );
    });
  });
}
