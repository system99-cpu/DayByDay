import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' show DatabaseException;

import 'test_utils.dart';

void main() {
  group('UX2 multiple check-ins and target history', () {
    test('target 3: first two not complete, third completes', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await repo.setDailyTarget(habit, 3);
      final h = repo.activeHabits.first;

      await repo.checkIn(h, day);
      expect(repo.isChecked(h, day), false);
      expect(repo.checkInCount(h, day), 1);

      await repo.checkIn(h, day);
      expect(repo.isChecked(h, day), false);
      expect(repo.checkInCount(h, day), 2);

      final third = await repo.checkIn(h, day);
      expect(third.alreadyChecked, false);
      expect(repo.isChecked(h, day), true);
      expect(repo.checkInCount(h, day), 3);
      await repo.flush();
    });

    test('after reaching target, normal check-in is blocked', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await repo.setDailyTarget(habit, 2);
      final h = repo.activeHabits.first;

      await repo.checkIn(h, day);
      await repo.checkIn(h, day);
      expect(repo.checkInCount(h, day), 2);

      final blocked = await repo.checkIn(h, day);
      expect(blocked.alreadyChecked, true);
      expect(repo.checkInCount(h, day), 2);
      await repo.flush();
    });

    test('undo by id updates count and completion state', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await repo.setDailyTarget(habit, 2);
      final h = repo.activeHabits.first;

      final r1 = await repo.checkIn(h, day);
      await repo.checkIn(h, day);
      expect(repo.checkInCount(h, day), 2);
      expect(repo.isChecked(h, day), true);

      await repo.undoCheckInById(h, r1.checkIn.id);
      expect(repo.checkInCount(h, day), 1);
      expect(repo.isChecked(h, day), false);
      await repo.flush();
    });

    test('batch undo recomputes state', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await repo.setDailyTarget(habit, 3);
      final h = repo.activeHabits.first;

      final r1 = await repo.checkIn(h, day);
      final r2 = await repo.checkIn(h, day);
      await repo.checkIn(h, day);
      expect(repo.checkInCount(h, day), 3);

      await repo.undoCheckIns(h, [r1.checkIn.id, r2.checkIn.id]);
      expect(repo.checkInCount(h, day), 1);
      expect(repo.isChecked(h, day), false);
      await repo.flush();
    });

    test('per-checkin notes are independent by id', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await repo.setDailyTarget(habit, 2);
      final h = repo.activeHabits.first;

      final r1 = await repo.checkIn(h, day);
      final r2 = await repo.checkIn(h, day);
      expect(r1.checkIn.id, isNot(r2.checkIn.id));

      await repo.updateCheckInNoteById(r1.checkIn.id, 'note1', habit: h, day: day);
      await repo.updateCheckInNoteById(r2.checkIn.id, 'note2', habit: h, day: day);

      final list = repo.checkInsForDay(h, day);
      expect(list.length, 2);
      final n1 = list.firstWhere((c) => c.id == r1.checkIn.id);
      final n2 = list.firstWhere((c) => c.id == r2.checkIn.id);
      expect(n1.note, 'note1');
      expect(n2.note, 'note2');
      await repo.flush();
    });

    test('same-day target changes upsert history', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime.now();
      final dayOnly = DateTime(day.year, day.month, day.day);

      await repo.setDailyTarget(habit, 2, effectiveDate: dayOnly);
      await repo.setDailyTarget(habit, 5, effectiveDate: dayOnly);

      // upsert: same effective date yields a single history entry whose
      // target is the latest value.
      final h = repo.activeHabits.first;
      expect(repo.targetFor(h, dayOnly), 5);
      await repo.flush();
    });

    test('database rejects duplicate (habit_id,effective_date) target history', () async {
      final db = await openTestDatabase();
      final dao = HabitDao(db.db);
      await dao.upsertTargetHistory(HabitTargetHistory(
        habitId: 'h1',
        dailyTargetCount: 2,
        effectiveDate: '2026-12-20',
        createdAtMs: 1000,
      ));
      await expectLater(
        db.db.insert('habit_target_history', {
          'habit_id': 'h1',
          'daily_target_count': 3,
          'effective_date': '2026-12-20',
          'created_at': 2000,
        }),
        throwsA(isA<DatabaseException>()),
      );
      await db.close();
    });

    test('future target does not change current cache', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final before = repo.activeHabits.first.dailyTargetCount;
      final future = DateTime.now().add(const Duration(days: 30));

      await repo.setDailyTarget(habit, 7, effectiveDate: future);
      final after = repo.activeHabits.first.dailyTargetCount;
      expect(after, before);
      await repo.flush();
    });

    test('targetFor uses effective target by date', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final now = DateTime.now();
      final beforeEffective = now;
      final effective = now.add(const Duration(days: 7));
      final afterEffective = now.add(const Duration(days: 10));

      await repo.setDailyTarget(habit, 4, effectiveDate: effective);
      final h = repo.activeHabits.first;

      // date before effective date but after initial history entry (today)
      // still uses old target 1.
      expect(repo.targetFor(h, beforeEffective), 1);
      expect(repo.targetFor(h, effective), 4);
      expect(repo.targetFor(h, afterEffective), 4);
      await repo.flush();
    });

    test('target 1 and 99 legal; 0 and 100 rejected', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );

      await repo.setDailyTarget(habit, 1);
      await repo.setDailyTarget(habit, 99);
      await expectLater(repo.setDailyTarget(habit, 0), throwsA(isA<FormatException>()));
      await expectLater(repo.setDailyTarget(habit, 100), throwsA(isA<FormatException>()));
      await repo.flush();
    });

    test('after reaching target, undo then re-checkin allowed', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await repo.setDailyTarget(habit, 1);
      final h = repo.activeHabits.first;

      await repo.checkIn(h, day);
      expect(repo.isChecked(h, day), true);

      final blocked = await repo.checkIn(h, day);
      expect(blocked.alreadyChecked, true);

      await repo.undoCheckIn(h, day);
      expect(repo.isChecked(h, day), false);

      final again = await repo.checkIn(h, day);
      expect(again.alreadyChecked, false);
      expect(repo.isChecked(h, day), true);
      await repo.flush();
    });
  });
}


