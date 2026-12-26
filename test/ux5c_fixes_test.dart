import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/home_page.dart';
import 'package:daily_habit/services/sound_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

class _FakeSound implements SoundPlayer {
  @override
  Future<void> playSuccess() async {}
  @override
  Future<void> dispose() async {}
}

void main() {
  group('UX5-C completed filter', () {
    testWidgets('completed nav shows only completed habits across categories',
        (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final cat = await repo.addCategory('健康');
        final h1 = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: cat.id,
        );
        await repo.addHabit(
          name: '读书',
          icon: Icons.menu_book,
          color: Colors.green,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.toggleCheckIn(h1, DateTime.now());
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('已完成'));
      await tester.pumpAndSettle();
      expect(find.text('喝水'), findsOneWidget);
      expect(find.text('读书'), findsNothing);
    });

    testWidgets('switching from completed to pending updates immediately',
        (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final h = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.toggleCheckIn(h, DateTime.now());
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('已完成'));
      await tester.pumpAndSettle();
      expect(find.text('喝水'), findsOneWidget);

      await tester.tap(find.text('待完成'));
      await tester.pumpAndSettle();
      expect(find.text('喝水'), findsNothing);
    });
  });

  group('UX5-C restore', () {
    test('restore clears deleted_at in DB and cache', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final dao = HabitDao(db.db);
      final habit = await repo.addHabit(
        name: '恢复测试',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      await repo.checkIn(habit, day);
      await repo.flush();
      await repo.deleteHabit(habit.id);
      await repo.flush();
      expect(repo.deletedHabits.length, 1);

      await repo.restoreHabit(habit.id);
      await repo.flush();

      expect(repo.deletedHabits, isEmpty);
      expect(repo.activeHabits.length, 1);
      final restored = repo.activeHabits.single;
      expect(restored.deletedAtMs, isNull);

      final stored = (await dao.loadHabits())
          .firstWhere((h) => h.id == habit.id);
      expect(stored.deletedAtMs, isNull);
      expect(repo.checkInCount(restored, day), 1);
    });
  });

  group('UX5-C undo completion', () {
    testWidgets('target1 undo makes uncompleted immediately', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.toggleCheckIn(habit, DateTime.now());
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('已完成'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('喝水'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('撤销打卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('撤销'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();

      expect(repo.isChecked(habit, DateTime.now()), isFalse);
    });

    test('target3 three checkins undo one becomes 2/3', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '喝水',
        icon: Icons.water_drop,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      await repo.setDailyTarget(habit, 3);
      await repo.flush();
      await repo.checkIn(habit, DateTime.now());
      await repo.checkIn(habit, DateTime.now());
      await repo.checkIn(habit, DateTime.now());
      await repo.flush();
      expect(repo.checkInCount(habit, DateTime.now()), 3);
      expect(repo.isChecked(habit, DateTime.now()), isTrue);

      await repo.undoCheckIn(habit, DateTime.now());
      await repo.flush();
      expect(repo.checkInCount(habit, DateTime.now()), 2);
      expect(repo.isChecked(habit, DateTime.now()), isFalse);
    });
  });

  group('UX5-C swipe', () {
    testWidgets('drag reveals actions', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('喝水'), const Offset(-230, 0));
      await tester.pumpAndSettle();
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('归档'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);
    });

    testWidgets('tap outside closes swipe actions', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.text('喝水'), const Offset(-230, 0));
      await tester.pumpAndSettle();
      expect(find.text('编辑'), findsOneWidget);

      final center = tester.getCenter(find.text('喝水'));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(find.text('编辑'), findsNothing);
    });
  });
}
