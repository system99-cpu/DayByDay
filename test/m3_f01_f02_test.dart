import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/categories_page.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

void main() {
  group('F01 图标', () {
    test('48 个图标、6 组 × 8、旧 16 个全部兼容', () {
      expect(kHabitIconGroups.length, 6);
      expect(kHabitIconGroups.every((g) => g.icons.length == 8), isTrue);
      expect(kHabitIcons.length, 48);
      expect(kHabitIcons.map((i) => i.codePoint).toSet().length, 48);
      expect(
        kHabitIconGroups.map((g) => g.name).toList(),
        ['健康饮食', '运动放松', '学习成长', '工作理财', '生活日常', '兴趣情绪'],
      );
      final oldIcons = <IconData>[
        Icons.flag,
        Icons.star,
        Icons.favorite,
        Icons.local_fire_department,
        Icons.self_improvement,
        Icons.menu_book,
        Icons.fitness_center,
        Icons.directions_run,
        Icons.water_drop,
        Icons.bed,
        Icons.brush,
        Icons.music_note,
        Icons.code,
        Icons.fastfood,
        Icons.savings,
        Icons.spa,
      ];
      final allCodePoints = kHabitIcons.map((i) => i.codePoint).toSet();
      for (final icon in oldIcons) {
        expect(
          allCodePoints.contains(icon.codePoint),
          isTrue,
          reason: '缺少旧图标 ${icon.codePoint}',
        );
      }
    });

  });

  group('F02 分类仓储与历史基础', () {
    test('分类计数含归档不含软删除；删除分类清空引用且保留打卡', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final dao = HabitDao(db.db);
      final cat = await repo.addCategory('健康');
      final active = await repo.addHabit(
        name: '活跃',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        categoryId: cat.id,
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final archived = await repo.addHabit(
        name: '归档',
        icon: Icons.star,
        color: Colors.green,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        categoryId: cat.id,
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final deleted = await repo.addHabit(
        name: '删除',
        icon: Icons.home,
        color: Colors.orange,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        categoryId: cat.id,
      );
      await repo.archiveHabit(archived.id);
      await repo.deleteHabit(deleted.id);
      final d21 = DateTime(2026, 12, 21);
      final d22 = DateTime(2026, 12, 22);
      await repo.checkIn(active, d21);
      await repo.checkIn(archived, d21);
      await repo.checkIn(deleted, d22);
      await repo.updateCheckInNote(archived, d21, '归档日志');
      await repo.flush();

      expect(repo.habitCountInCategory(cat.id), 2);
      expect(repo.visibleHabits.map((h) => h.id).toSet(),
          {active.id, archived.id});

      final all = repo.allCheckInRecords();
      expect(all.length, 2);
      expect(all.any((r) => r.habitId == deleted.id), isFalse);
      expect(all.first.habitId, active.id, reason: '同日按习惯创建时间升序');
      expect(all.last.habitId, archived.id);
      expect(all.last.archived, isTrue);
      expect(all.last.note, '归档日志');
      expect(repo.checkInsForHabit(archived.id).single.note, '归档日志');
      expect(repo.checkInsForHabit(deleted.id), isEmpty);
      expect(repo.checkInFor(active, d21)?.note, '');

      // 分类删除：活跃与归档习惯回到未分类；软删除习惯引用也清空；打卡保留。
      await repo.deleteCategory(cat.id);
      await repo.flush();
      expect(repo.activeCategories, isEmpty);
      expect(repo.activeHabits.single.categoryId, isNull);
      expect(repo.archivedHabits.single.categoryId, isNull);
      final rows = await dao.loadHabits();
      expect(rows.length, 3);
      expect(rows.every((h) => h.categoryId == null), isTrue);
      final checkIns = await dao.loadCheckIns();
      expect(checkIns.length, 3);
      expect(repo.allCheckInRecords().length, 2);
      await repo.flush();
    });
  });

  group('F02 分类管理页', () {
    testWidgets('空态→新建→重名内联错误→改名→删除确认与引用回退', (tester) async {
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
          child: const MaterialApp(home: CategoriesPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('习惯分类'), findsOneWidget);
      expect(
        find.text('拖动右侧把手调整顺序；删除分类不会删除习惯，习惯会回到「未分类」。'),
        findsOneWidget,
      );
      expect(find.text('健康'), findsOneWidget);
      expect(find.text('1 个习惯'), findsOneWidget);

      // 新建（带首尾空格，trim 后保存）。
      await tester.tap(find.text('新建分类'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), ' 学习 ');
      await tester.tap(find.text('保存'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(repo.activeCategories.map((c) => c.name).toList(), ['健康', '学习']);
      expect(find.text('学习'), findsOneWidget);

      // 重名：弹窗内联错误，不关闭、不写库。
      await tester.tap(find.text('新建分类'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '健康');
      await tester.tap(find.text('保存'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(find.text('分类名称已存在'), findsOneWidget);
      expect(find.text('新建分类'), findsWidgets);
      expect(repo.activeCategories.length, 2);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      // 改名。
      await tester.tap(find.byTooltip('编辑分类').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '健康作息');
      await tester.tap(find.text('保存'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(
        repo.activeCategories.map((c) => c.name).toList(),
        ['健康作息', '学习'],
      );
      expect(find.text('健康作息'), findsOneWidget);

      // 删除确认：取消不变，确认后引用清空、打卡记录保留。
      await tester.tap(find.byTooltip('删除分类').first);
      await tester.pumpAndSettle();
      expect(find.text('删除分类「健康作息」？'), findsOneWidget);
      expect(
        find.text('该分类下的 1 个习惯将回到「未分类」，打卡记录不受影响。'),
        findsOneWidget,
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.activeCategories.length, 2);

      await tester.tap(find.byTooltip('删除分类').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(repo.activeCategories.map((c) => c.name).toList(), ['学习']);
      expect(repo.activeHabits.single.categoryId, isNull);
      expect(find.text('健康作息'), findsNothing);
      await tester.runAsync(() => repo.flush());
    });
  });
}
