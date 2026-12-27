import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/home_page.dart';
import 'package:daily_habit/services/sound_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

class _FakeSound implements SoundPlayer {
  int playCount = 0;
  @override
  Future<void> playSuccess() async {
    playCount++;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  group('UX1 home grid', () {
    testWidgets('default hides completed; show toggle reveals them', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.toggleCheckIn(repo.activeHabits.first, DateTime.now());
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      // completed hidden by default
      expect(find.text('喝水'), findsNothing);
      expect(find.text('今天的习惯都完成了'), findsOneWidget);

      await tester.tap(find.text('查看已完成'));
      await tester.pumpAndSettle();
      expect(find.text('喝水'), findsOneWidget);
    });

    testWidgets('multi-target shows 0/N then increments', (tester) async {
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
        await repo.setDailyTarget(habit, 3);
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0/3'), findsOneWidget);

      await tester.tap(find.text('喝水'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(find.text('1/3'), findsOneWidget);

      await tester.tap(find.text('喝水'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);

      await tester.tap(find.text('喝水'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      // completed: shows 已完成
      expect(find.text('已完成'), findsOneWidget);
    });

    testWidgets('completed habit tap opens read-only detail with undo', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final habit = await repo.addHabit(
          name: '阅读',
          icon: Icons.menu_book,
          color: Colors.green,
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

      await tester.tap(find.text('查看已完成'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('阅读'));
      await tester.pumpAndSettle();
      expect(find.text('打卡日志'), findsOneWidget);
      expect(find.text('撤销打卡'), findsOneWidget);

      await tester.tap(find.text('撤销打卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('撤销'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();

      final habit = repo.activeHabits.first;
      expect(repo.isChecked(habit, DateTime.now()), isFalse);
      // count reset
      expect(find.text('0/1'), findsOneWidget);
    });

    testWidgets('category grouping shows category title and habit', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final cat = await repo.addCategory('健康');
        await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: cat.id,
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

      expect(find.text('健康 · 1'), findsOneWidget);
      expect(find.text('喝水'), findsOneWidget);
    });

    testWidgets('swipe actions available on home card', (tester) async {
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

    testWidgets('pending hides completed-only category and counts visible habits',
        (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final health = await repo.addCategory('健康');
        final study = await repo.addCategory('学习');
        await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: health.id,
        );
        final run = await repo.addHabit(
          name: '跑步',
          icon: Icons.directions_run,
          color: Colors.orange,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: health.id,
        );
        await repo.addHabit(
          name: '阅读',
          icon: Icons.menu_book,
          color: Colors.green,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: study.id,
        );
        await repo.toggleCheckIn(run, DateTime.now());
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      // 健康下跑步已完成被隐藏，标题只算可见的喝水。
      expect(find.text('健康 · 1'), findsOneWidget);
      expect(find.text('学习 · 1'), findsOneWidget);
      expect(find.text('跑步'), findsNothing);

      // 喝水也完成后，健康分类整体不显示标题。
      await tester.tap(find.text('喝水'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(find.textContaining('健康 ·'), findsNothing);
      expect(find.text('学习 · 1'), findsOneWidget);

      // 切到全部仍隐藏已完成：健康下两个都已完成，不显示标题。
      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.textContaining('健康 ·'), findsNothing);
      expect(find.text('学习 · 1'), findsOneWidget);
      // 打开显示已完成后，两个分类都显示且数量为全部。
      await tester.tap(find.byKey(const ValueKey('show-completed-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('健康 · 2'), findsOneWidget);
      expect(find.text('学习 · 1'), findsOneWidget);
      expect(find.text('跑步'), findsOneWidget);
    });

    testWidgets('all and completed tabs hide empty categories and count visible',
        (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final health = await repo.addCategory('健康');
        final study = await repo.addCategory('学习');
        final water = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: health.id,
        );
        await repo.addHabit(
          name: '跑步',
          icon: Icons.directions_run,
          color: Colors.orange,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: health.id,
        );
        await repo.addHabit(
          name: '阅读',
          icon: Icons.menu_book,
          color: Colors.green,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: study.id,
        );
        await repo.toggleCheckIn(water, DateTime.now());
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      // 全部页签默认仍隐藏已完成：健康只算跑步；学习没有已完成也照常显示。
      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.text('健康 · 1'), findsOneWidget);
      expect(find.text('学习 · 1'), findsOneWidget);
      expect(find.text('喝水'), findsNothing);

      // 已完成页签：学习下没有已完成习惯，不显示标题；健康只算 1 个。
      await tester.tap(find.text('已完成'));
      await tester.pumpAndSettle();
      expect(find.text('健康 · 1'), findsOneWidget);
      expect(find.textContaining('学习 ·'), findsNothing);
      expect(find.text('喝水'), findsOneWidget);
      expect(find.text('阅读'), findsNothing);

      // 分类页签：待完成下健康只算可见的跑步，喝水的已完成被隐藏。
      await tester.tap(find.text('待完成'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('健康'));
      await tester.pumpAndSettle();
      expect(find.text('健康 · 1'), findsOneWidget);
      expect(find.text('跑步'), findsOneWidget);
      expect(find.text('喝水'), findsNothing);
    });

    testWidgets('collapse category hides habits', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final cat = await repo.addCategory('健康');
        await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: cat.id,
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

      expect(find.text('喝水'), findsOneWidget);
      // tap category title to collapse
      await tester.tap(find.text('健康 · 1'));
      await tester.pumpAndSettle();
      expect(find.text('喝水'), findsNothing);
    });
  });
}
