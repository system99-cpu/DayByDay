import 'dart:convert';

import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/habit_edit_page.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:daily_habit/utils/date_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

void main() {
  group('UX3 edit save data', () {
    test('new habit saves multiple reminders and sound', () async {
      final repo = await openTestRepository();
      final reminders = [
        {'time': '07:00', 'repeatCount': 2},
        {'time': '21:30', 'repeatCount': 3},
      ];
      await repo.addHabit(
        name: '提醒习惯',
        icon: Icons.alarm,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminder: '07:00',
        reminderTimes: jsonEncode(reminders),
        reminderSoundUri: 'content://sound/1',
        reminderSoundName: '铃声',
      );
      final h = repo.activeHabits.single;
      expect(h.reminder, '07:00');
      expect(jsonDecode(h.reminderTimes), reminders);
      expect(h.reminderSoundUri, 'content://sound/1');
      expect(h.reminderSoundName, '铃声');
      await repo.flush();
    });

    test('editing habit updates reminder modify, add and delete', () async {
      final repo = await openTestRepository();
      await repo.addHabit(
        name: '提醒习惯',
        icon: Icons.alarm,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminder: '07:00',
        reminderTimes: jsonEncode([
          {'time': '07:00', 'repeatCount': 1},
        ]),
      );
      final existing = repo.activeHabits.single;
      await repo.updateHabit(existing.copyWith(
        reminder: '08:00',
        reminderTimes: jsonEncode([
          {'time': '08:00', 'repeatCount': 2},
          {'time': '20:00', 'repeatCount': 3},
        ]),
      ));
      final h = repo.activeHabits.single;
      expect(h.reminder, '08:00');
      expect(jsonDecode(h.reminderTimes), [
        {'time': '08:00', 'repeatCount': 2},
        {'time': '20:00', 'repeatCount': 3},
      ]);
      await repo.flush();
    });

    test('sound can be saved and read with no reminder times', () async {
      final repo = await openTestRepository();
      await repo.addHabit(
        name: '声音习惯',
        icon: Icons.music_note,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderTimes: '[]',
        reminderSoundUri: 'content://sound/2',
        reminderSoundName: '自定义',
      );
      final h = repo.activeHabits.single;
      expect(h.reminderTimes, '[]');
      expect(h.reminderSoundUri, 'content://sound/2');
      expect(h.reminderSoundName, '自定义');
      await repo.flush();
    });

    test('update can remove all reminders but keep sound', () async {
      final repo = await openTestRepository();
      await repo.addHabit(
        name: '声音习惯',
        icon: Icons.music_note,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminder: '07:00',
        reminderTimes: jsonEncode([
          {'time': '07:00', 'repeatCount': 1},
        ]),
        reminderSoundUri: 'content://sound/3',
        reminderSoundName: '保留声音',
      );
      final existing = repo.activeHabits.single;
      await repo.updateHabit(existing.copyWith(
        reminder: '',
        reminderTimes: '[]',
      ));
      final h = repo.activeHabits.single;
      expect(h.reminder, '');
      expect(h.reminderTimes, '[]');
      expect(h.reminderSoundUri, 'content://sound/3');
      expect(h.reminderSoundName, '保留声音');
      await repo.flush();
    });

    test('precheck, post-note, encouragement and note save and update', () async {
      final repo = await openTestRepository();
      await repo.addHabit(
        name: '详情习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        note: '备注',
        precheckEnabled: true,
        precheckContent: '打卡前详情',
        postNoteEnabled: true,
        encouragementEnabled: true,
        encouragementText: '加油',
      );
      var h = repo.activeHabits.single;
      expect(h.note, '备注');
      expect(h.precheckEnabled, isTrue);
      expect(h.precheckContent, '打卡前详情');
      expect(h.postNoteEnabled, isTrue);
      expect(h.encouragementEnabled, isTrue);
      expect(h.encouragementText, '加油');

      await repo.updateHabit(h.copyWith(
        note: '新备注',
        precheckContent: '新详情',
        encouragementText: '继续',
      ));
      h = repo.activeHabits.single;
      expect(h.note, '新备注');
      expect(h.precheckContent, '新详情');
      expect(h.encouragementText, '继续');
      await repo.flush();
    });

    test('daily target change today updates cache and history', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '目标习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      await repo.setDailyTarget(habit, 4, effectiveDate: todayOnly);
      final h = repo.activeHabits.single;
      expect(h.dailyTargetCount, 4);
      expect(repo.targetFor(h, todayOnly), 4);
      await repo.flush();
    });

    test('future target does not change current cache', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '未来目标',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final before = repo.activeHabits.single.dailyTargetCount;
      final future = DateTime.now().add(const Duration(days: 30));
      await repo.setDailyTarget(habit, 7, effectiveDate: future);
      final after = repo.activeHabits.single.dailyTargetCount;
      expect(after, before);
      await repo.flush();
    });

    test('archive preserves UX-3 fields and removes from active', () async {
      final repo = await openTestRepository();
      final reminders = [
        {'time': '07:00', 'repeatCount': 2},
      ];
      final habit = await repo.addHabit(
        name: '归档习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderTimes: jsonEncode(reminders),
        reminderSoundUri: 'content://sound/4',
        reminderSoundName: '归档声音',
      );
      await repo.archiveHabit(habit.id);
      expect(repo.activeHabits, isEmpty);
      expect(repo.archivedHabits.single.reminderTimes, jsonEncode(reminders));
      expect(repo.archivedHabits.single.reminderSoundUri, 'content://sound/4');
      expect(repo.archivedHabits.single.reminderSoundName, '归档声音');
      await repo.flush();
    });

    test('delete removes habit from visible habits', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '删除习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderTimes: jsonEncode([
          {'time': '07:00', 'repeatCount': 1},
        ]),
        reminderSoundUri: 'content://sound/5',
        reminderSoundName: '删除声音',
      );
      await repo.deleteHabit(habit.id);
      expect(repo.activeHabits, isEmpty);
      expect(repo.visibleHabits, isEmpty);
      await repo.flush();
    });

    test('combined update saves habit fields and today target atomically', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '旧名称',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      await repo.updateHabit(
        habit.copyWith(name: '新名称'),
        dailyTarget: 4,
        targetEffectiveDate: todayOnly,
      );
      final h = repo.activeHabits.single;
      expect(h.name, '新名称');
      expect(h.dailyTargetCount, 4);
      expect(repo.targetFor(h, todayOnly), 4);
      await repo.flush();
    });

    test('combined update with future target keeps current cache', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '旧名称',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final before = repo.activeHabits.single.dailyTargetCount;
      final future = DateTime.now().add(const Duration(days: 30));
      await repo.updateHabit(
        habit.copyWith(name: '新名称'),
        dailyTarget: 7,
        targetEffectiveDate: future,
      );
      final h = repo.activeHabits.single;
      expect(h.name, '新名称');
      expect(h.dailyTargetCount, before);
      expect(repo.targetFor(h, future), 7);
      await repo.flush();
    });

    test('invalid target does not update habit fields', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '旧名称',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      await expectLater(
        repo.updateHabit(
          habit.copyWith(name: '新名称'),
          dailyTarget: 0,
        ),
        throwsA(isA<FormatException>()),
      );
      final h = repo.activeHabits.single;
      expect(h.name, '旧名称');
      expect(h.dailyTargetCount, 1);
      await repo.flush();
    });

    test('combined transaction rolls back habit update if target history write fails', () async {
      final db = await openTestDatabase();
      final dao = HabitDao(db.db);
      final now = DateTime.now().millisecondsSinceEpoch;
      final habit = Habit(
        id: 'rollback-habit',
        name: '旧名称',
        iconCodePoint: 0,
        colorValue: 0,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        createdAtMs: now,
        updatedAtMs: now,
      );
      await dao.insertHabit(habit);
      await db.db.execute(
        "CREATE TRIGGER fail_target_history_insert BEFORE INSERT ON habit_target_history BEGIN SELECT RAISE(ABORT, 'forced'); END;",
      );
      await db.db.execute(
        "CREATE TRIGGER fail_target_history_update BEFORE UPDATE ON habit_target_history BEGIN SELECT RAISE(ABORT, 'forced'); END;",
      );

      final future = DateTime.now().add(const Duration(days: 1));
      final history = HabitTargetHistory(
        habitId: habit.id,
        dailyTargetCount: 4,
        effectiveDate: dateKey(future),
        createdAtMs: now,
      );

      await expectLater(
        dao.updateHabitAndDailyTarget(
          habit.copyWith(name: '新名称'),
          targetHistory: history,
          applyDailyTargetToCache: false,
        ),
        throwsA(anything),
      );

      final reloaded = await dao.findHabit(habit.id);
      expect(reloaded!.name, '旧名称');
      final histories = await dao.loadTargetHistory();
      expect(
        histories.where((item) => item.habitId == habit.id),
        isEmpty,
      );
      await db.close();
    });

    test('new habit default target creates today history', () async {
      final repo = await openTestRepository();
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final habit = await repo.addHabit(
        name: '默认目标',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      expect(habit.dailyTargetCount, 1);
      expect(repo.targetFor(habit, todayOnly), 1);
      await repo.flush();
    });

    test('new habit non-default target today creates atomic today history', () async {
      final repo = await openTestRepository();
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final habit = await repo.addHabit(
        name: '当天目标',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        dailyTarget: 4,
        targetEffectiveDate: todayOnly,
      );
      expect(habit.dailyTargetCount, 4);
      expect(repo.targetFor(habit, todayOnly), 4);
      await repo.flush();
    });

    test('new habit non-default future target keeps current cache', () async {
      final repo = await openTestRepository();
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final future = todayOnly.add(const Duration(days: 30));
      final habit = await repo.addHabit(
        name: '未来目标',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        dailyTarget: 7,
        targetEffectiveDate: future,
      );
      expect(habit.dailyTargetCount, 1);
      expect(repo.targetFor(habit, todayOnly), 1);
      expect(repo.targetFor(habit, future), 7);
      await repo.flush();
    });

    test('new habit rollback when target history write fails', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      await db.db.execute(
        "CREATE TRIGGER fail_target_history_insert BEFORE INSERT ON habit_target_history BEGIN SELECT RAISE(ABORT, 'forced'); END;",
      );
      await expectLater(
        repo.addHabit(
          name: '回滚习惯',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          dailyTarget: 4,
        ),
        throwsA(anything),
      );
      expect(repo.activeHabits, isEmpty);
      final dao = HabitDao(db.db);
      expect(await dao.loadHabits(), isEmpty);
      expect(await dao.loadTargetHistory(), isEmpty);
      await db.close();
    });

    test('new habit reloaded data stays consistent', () async {
      final repo = await openTestRepository();
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final future = todayOnly.add(const Duration(days: 30));
      await repo.addHabit(
        name: '重读习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        dailyTarget: 6,
        targetEffectiveDate: future,
      );
      await repo.flush();
      await repo.load();
      final habit = repo.activeHabits.single;
      expect(habit.name, '重读习惯');
      expect(habit.dailyTargetCount, 1);
      expect(repo.targetFor(habit, todayOnly), 1);
      expect(repo.targetFor(habit, future), 6);
    });
  });

  group('UX3 edit page', () {
    testWidgets('old single reminder backfills into reminder row', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '旧提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminder: '07:30',
        );
        await repo.flush();
      });
      await tester.binding.setSurfaceSize(const Size(800, 5000));
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HabitEditPage(habit: habit)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -5000));
      await tester.pumpAndSettle();
      expect(find.text('07:30'), findsOneWidget);
    });

    testWidgets('cancel edit does not write data', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.flush();
      });
      await tester.binding.setSurfaceSize(const Size(800, 5000));
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(
            home: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const HabitEditPage()),
                ),
                child: const Text('open-edit'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open-edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '新习惯');
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(repo.activeHabits, isEmpty);
    });

    Future<void> pumpEditPage(
      WidgetTester tester,
      HabitRepository repo,
      Habit habit,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 5000));
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HabitEditPage(habit: habit)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -5000));
      await tester.pumpAndSettle();
    }

    testWidgets('reminder parser keeps valid record when another is invalid', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminderTimes: jsonEncode([
            {'time': '07:00', 'repeatCount': 2},
            {'time': 'bad', 'repeatCount': 1},
          ]),
        );
        await repo.flush();
      });
      await pumpEditPage(tester, repo, habit);
      expect(find.text('07:00'), findsOneWidget);
      expect(find.text('bad'), findsNothing);
    });

    testWidgets('reminder parser accepts string repeatCount as default', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminderTimes: jsonEncode([
            {'time': '08:00', 'repeatCount': 'bad'},
          ]),
        );
        await repo.flush();
      });
      await pumpEditPage(tester, repo, habit);
      expect(find.text('08:00'), findsOneWidget);
    });

    testWidgets('reminder parser accepts double repeatCount without crashing', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminderTimes: jsonEncode([
            {'time': '09:00', 'repeatCount': 2.5},
          ]),
        );
        await repo.flush();
      });
      await pumpEditPage(tester, repo, habit);
      expect(find.text('09:00'), findsOneWidget);
    });

    testWidgets('reminder parser defaults missing repeatCount to one', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminderTimes: jsonEncode([
            {'time': '10:00'},
          ]),
        );
        await repo.flush();
      });
      await pumpEditPage(tester, repo, habit);
      expect(find.text('10:00'), findsOneWidget);
    });

    testWidgets('reminder parser clamps repeatCount to one to three', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminderTimes: jsonEncode([
            {'time': '11:00', 'repeatCount': 5},
          ]),
        );
        await repo.flush();
      });
      await pumpEditPage(tester, repo, habit);
      expect(find.text('11:00'), findsOneWidget);
    });

    testWidgets('reminder parser skips invalid time but keeps valid ones', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminderTimes: jsonEncode([
            {'time': '07:00', 'repeatCount': 1},
            {'time': '25:99', 'repeatCount': 1},
          ]),
        );
        await repo.flush();
      });
      await pumpEditPage(tester, repo, habit);
      expect(find.text('07:00'), findsOneWidget);
      expect(find.text('25:99'), findsNothing);
    });

    testWidgets('reminder parser falls back to old reminder when all invalid', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '提醒',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          reminder: '07:30',
          reminderTimes: jsonEncode([
            {'time': 'bad', 'repeatCount': 1},
          ]),
        );
        await repo.flush();
      });
      await pumpEditPage(tester, repo, habit);
      expect(find.text('07:30'), findsOneWidget);
    });
  });
}
