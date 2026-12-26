import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/habit_edit_page.dart';
import 'package:daily_habit/pages/home_page.dart';
import 'package:daily_habit/services/sound_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

Habit _habit({
  required String id,
  String? timePeriod,
  String reminderTimes = '[]',
  int createdAtMs = 1000,
}) {
  return Habit(
    id: id,
    name: id,
    iconCodePoint: Icons.flag.codePoint,
    colorValue: 0xFF6C8CFF,
    weekdays: const [1, 2, 3, 4, 5, 6, 7],
    createdAtMs: createdAtMs,
    updatedAtMs: createdAtMs,
    reminderTimes: reminderTimes,
    timePeriod: timePeriod,
  );
}

void main() {
  group('时间段与时间排序', () {
    test('时间段默认分钟数与提醒时间优先级', () {
      expect(_habit(id: 'a', timePeriod: 'morning').timeSortMinutes, 360);
      expect(_habit(id: 'b', timePeriod: 'noon').timeSortMinutes, 720);
      expect(_habit(id: 'c', timePeriod: 'evening').timeSortMinutes, 1080);
      expect(_habit(id: 'd').timeSortMinutes, isNull);
      expect(
        _habit(
          id: 'e',
          timePeriod: 'evening',
          reminderTimes: '[{"time":"07:30","repeatCount":1}]',
        ).timeSortMinutes,
        450,
      );
      expect(
        _habit(id: 'f', reminderTimes: '[{"time":"21:05","repeatCount":1}]')
            .timeSortMinutes,
        1265,
      );
    });

    test('compareByTime 从早到晚，未设置时间排最后', () {
      final list = [
        _habit(id: 'none'),
        _habit(id: 'evening', timePeriod: 'evening', createdAtMs: 1000),
        _habit(id: 'noon', timePeriod: 'noon', createdAtMs: 1001),
        _habit(id: 'morning', timePeriod: 'morning', createdAtMs: 1002),
        _habit(
          id: 'early',
          timePeriod: 'morning',
          reminderTimes: '[{"time":"05:30","repeatCount":1}]',
          createdAtMs: 1003,
        ),
      ]..sort(Habit.compareByTime);
      expect(list.map((h) => h.id).toList(), [
        'early',
        'morning',
        'noon',
        'evening',
        'none',
      ]);
    });

    test('非法时间段校验失败', () {
      expect(
        _habit(id: 'x', timePeriod: 'night').validateForSave(),
        '时间段不正确',
      );
      expect(_habit(id: 'y', timePeriod: 'noon').validateForSave(), isNull);
    });

    test('数据库与 JSON 往返保留时间段', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      await repo.addHabit(
        name: '晨间冥想',
        icon: Icons.self_improvement,
        color: Colors.blue,
        weekdays: const [1, 2, 3, 4, 5, 6, 7],
        timePeriod: 'morning',
      );
      await repo.flush();
      final dao = HabitDao(db.db);
      final loaded = (await dao.loadHabits()).single;
      expect(loaded.timePeriod, 'morning');
      final json = loaded.toJson();
      expect(json['timePeriod'], 'morning');
      expect(Habit.fromJson(json).timePeriod, 'morning');
      await db.close();
    });
  });

  group('待完成页按时间排序', () {
    testWidgets('分组和卡片按早上到晚上排列，时间段不再算未分类', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.addHabit(
          name: '晚间复盘',
          icon: Icons.book,
          color: Colors.purple,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          timePeriod: 'evening',
        );
        await repo.addHabit(
          name: '晨间冥想',
          icon: Icons.self_improvement,
          color: Colors.blue,
          weekdays: const [1, 2, 3, 4, 5, 6, 7],
          timePeriod: 'morning',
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

      final morningTitle = tester.getTopLeft(find.text('早上 · 1'));
      final eveningTitle = tester.getTopLeft(find.text('晚上 · 1'));
      expect(morningTitle.dy, lessThan(eveningTitle.dy));
      expect(find.text('未分类 · 2'), findsNothing);
    });

    testWidgets('编辑页把时间段放在分类里，点击后选择早上/中午/晚上', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.addCategory('运动');
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: HabitEditPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '午间散步');
      await tester.pump();
      expect(find.text('时间段'), findsOneWidget);
      expect(find.byKey(const ValueKey('time-period-morning')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('category-time-period')));
      await tester.pumpAndSettle();
      expect(find.text('早上'), findsOneWidget);
      expect(find.text('中午'), findsOneWidget);
      expect(find.text('晚上'), findsOneWidget);

      // 选自定义分类会取消时间段。
      await tester.tap(find.text('运动'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('time-period-noon')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('category-time-period')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('time-period-noon')));
      await tester.pumpAndSettle();

      await tester.dragUntilVisible(
        find.text('创建习惯'),
        find.byType(ListView),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('创建习惯'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();

      final habit = repo.activeHabits.single;
      expect(habit.name, '午间散步');
      expect(habit.timePeriod, 'noon');
      expect(habit.categoryId, isNull);
      await tester.runAsync(() => repo.flush());
    });
  });
}

class _FakeSound implements SoundPlayer {
  @override
  Future<void> playSuccess() async {}

  @override
  Future<void> dispose() async {}
}
