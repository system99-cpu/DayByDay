import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/backup_codec.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/history_page.dart';
import 'package:daily_habit/pages/home_page.dart';
import 'package:daily_habit/pages/settings_page.dart';
import 'package:daily_habit/services/sound_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:daily_habit/utils/date_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

class TestSoundPlayer extends SoundPlayer {
  int playCount = 0;

  @override
  Future<void> playSuccess() async {
    playCount++;
  }

  @override
  Future<void> dispose() async {}
}

Future<void> _settleDb(WidgetTester tester, HabitRepository repo) async {
  await tester.pump();
  await tester.runAsync(() => repo.flush());
  await tester.pumpAndSettle();
}

Future<void> _dragLeft(WidgetTester tester, Finder finder) async {
  await tester.drag(finder, const Offset(-230, 0));
  await tester.pumpAndSettle();
}

void main() {
  group('F07 今日页分区、筛选、自动移动、撤销与历史', () {
    testWidgets('分类筛选与待完成/已完成分区；打卡移动与撤销移动', (tester) async {
      late HabitRepository repo;
      late Habit water;
      late Habit read;
      final sound = TestSoundPlayer();
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final health = await repo.addCategory('健康');
        water = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: health.id,
        );
        await Future<void>.delayed(const Duration(milliseconds: 2));
        read = await repo.addHabit(
          name: '读书',
          icon: Icons.menu_book,
          color: Colors.green,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        final archived = await repo.addHabit(
          name: '归档习惯',
          icon: Icons.star,
          color: Colors.orange,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: health.id,
        );
        await repo.archiveHabit(archived.id);
        await repo.toggleCheckIn(read, DateTime.now());
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: sound)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('已完成 1 / 2'), findsOneWidget);
      expect(find.text('全部'), findsOneWidget);
      expect(find.text('未分类'), findsOneWidget);
      expect(find.text('健康'), findsOneWidget);
      expect(find.text('喝水'), findsOneWidget);
      expect(find.text('读书'), findsNothing);
      expect(find.text('归档习惯'), findsNothing);

      // 未分类筛选：只有已完成的读书；待完成为空态，查看已完成切页签。
      await tester.tap(find.text('未分类'));
      await tester.pumpAndSettle();
      expect(find.text('已完成 1 / 1'), findsOneWidget);
      expect(find.text('今天的习惯都完成了'), findsOneWidget);
      await tester.tap(find.text('查看已完成'));
      await tester.pumpAndSettle();
      expect(find.text('读书'), findsOneWidget);
      expect(find.text('喝水'), findsNothing);

      // 切到健康分类：待完成有喝水；点击打卡后自动消失、已完成出现，不自动切页签。
      await tester.tap(find.text('健康'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('待完成'));
      await tester.pumpAndSettle();
      expect(find.text('喝水'), findsOneWidget);
      expect(find.text('已完成 0 / 1'), findsOneWidget);
      await tester.tap(find.text('喝水'));
      await _settleDb(tester, repo);
      expect(repo.isChecked(water, DateTime.now()), isTrue);
      expect(sound.playCount, 1, reason: '默认开启时成功打卡播放一次');
      expect(find.text('打卡成功'), findsNothing);
      expect(find.text('今天的习惯都完成了'), findsOneWidget);
      expect(find.text('已完成 1 / 1'), findsOneWidget);

      // 查看已完成 → 点击卡片打开完成详情 → 撤销 → 自动回到待完成。
      await tester.tap(find.text('查看已完成'));
      await tester.pumpAndSettle();
      expect(find.text('喝水'), findsOneWidget);
      await tester.tap(find.text('喝水'));
      await tester.pumpAndSettle();
      expect(find.text('打卡日志'), findsOneWidget);
      await tester.tap(find.text('撤销打卡'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('撤销'));
      await _settleDb(tester, repo);
      expect(repo.isChecked(water, DateTime.now()), isFalse);
      expect(sound.playCount, 1, reason: '撤销不播放声音');
      expect(find.text('已撤销，已回到待完成'), findsNothing, reason: '撤销后不显示会遮挡页面的提示栏');
      expect(find.text('喝水'), findsOneWidget);
      expect(find.text('今天的习惯都完成了'), findsNothing);
      await tester.runAsync(() => repo.flush());
    });

    testWidgets('未来日期允许查看但点击提示不能打卡且不写记录', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      final sound = TestSoundPlayer();
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.setSoundEnabled(true);
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: sound)),
        ),
      );
      await tester.pumpAndSettle();

      // 打开日期选择器并选择明天。
      final today = dateOnly(DateTime.now());
      final future = DateTime(today.year, today.month, today.day + 1);
      await tester.tap(find.textContaining('今天 ·'));
      await tester.pumpAndSettle();
      if (future.month != today.month) {
        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('${future.day}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('喝水'), findsOneWidget);
      await tester.tap(find.text('喝水'));
      await tester.pumpAndSettle();
      expect(find.text('未来日期不能打卡'), findsOneWidget);
      expect(repo.isChecked(habit, future), isFalse);
      expect(repo.allCheckInRecords(), isEmpty);
      expect(sound.playCount, 0);
      await tester.runAsync(() => repo.flush());
    });

    testWidgets('历史页显示全部未删除习惯（含已归档）有效记录，点击只读', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final active = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await Future<void>.delayed(const Duration(milliseconds: 2));
        final archived = await repo.addHabit(
          name: '归档习惯',
          icon: Icons.star,
          color: Colors.orange,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        final deleted = await repo.addHabit(
          name: '删除习惯',
          icon: Icons.home,
          color: Colors.red,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.archiveHabit(archived.id);
        await repo.deleteHabit(deleted.id);
        final d21 = DateTime(2026, 12, 21);
        final d22 = DateTime(2026, 12, 22);
        await repo.checkIn(active, d21);
        await repo.updateCheckInNote(active, d21, '日志A');
        await repo.checkIn(active, d22);
        await repo.checkIn(archived, d21);
        await repo.updateCheckInNote(archived, d21, '归档日志');
        await repo.checkIn(deleted, d21);
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: HistoryPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('历史记录'), findsOneWidget);
      expect(find.text('喝水'), findsNWidgets(2));
      expect(find.text('归档习惯'), findsOneWidget);
      expect(find.text('删除习惯'), findsNothing);
      expect(find.text('已归档'), findsOneWidget);
      expect(find.text('无日志'), findsOneWidget);
      expect(find.textContaining('12月22日 周二'), findsOneWidget);
      expect(find.textContaining('完成 '), findsNWidgets(3));

      // 点击已归档记录 → 只读完成详情：可编辑日志，不显示撤销。
      await tester.tap(find.text('归档习惯'));
      await tester.pumpAndSettle();
      expect(find.text('打卡日志'), findsOneWidget);
      expect(find.text('归档日志'), findsWidgets);
      expect(find.text('编辑日志'), findsOneWidget);
      expect(find.text('撤销打卡'), findsNothing);
      await tester.runAsync(() => repo.flush());
    });

    testWidgets('历史页空态', (tester) async {
      final repo = (await tester.runAsync(openTestRepository))!;
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: HistoryPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('还没有打卡记录'), findsOneWidget);
    });
  });

  group('F08 左滑管理、归档撤销/恢复与两步删除', () {
    testWidgets('今日页左滑归档→撤销；两步删除取消/返回/确认', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      final sound = TestSoundPlayer();
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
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
          child: MaterialApp(home: HomePage(soundPlayer: sound)),
        ),
      );
      await tester.pumpAndSettle();

      await _dragLeft(tester, find.text('喝水'));
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('归档'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);

      // 归档直接执行，SnackBar 精确文案 + 撤销恢复。
      await tester.tap(find.text('归档'));
      await _settleDb(tester, repo);
      expect(repo.activeHabits, isEmpty);
      expect(repo.archivedHabits.single.id, habit.id);
      expect(
        find.text('已归档「喝水」，可在 设置 → 已归档习惯 中恢复'),
        findsOneWidget,
      );
      expect(find.text('撤销'), findsOneWidget);
      expect(sound.playCount, 0, reason: '归档不播放声音');
      await tester.tap(find.text('撤销'));
      await _settleDb(tester, repo);
      expect(repo.activeHabits.single.id, habit.id);
      expect(find.text('喝水'), findsOneWidget);

      // 两步删除：第一步取消不变。
      await _dragLeft(tester, find.text('喝水'));
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除「喝水」？'), findsOneWidget);
      expect(
        find.text(
          '删除后，该习惯及其打卡记录将不再显示在今日、日历和统计中。'
          '历史打卡数据仍保留在本机备份里，但无法在应用内恢复。建议优先选择归档。',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.visibleHabits.length, 1);

      // 第一步继续删除 → 第二步返回不变。
      await _dragLeft(tester, find.text('喝水'));
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续删除'));
      await tester.pumpAndSettle();
      expect(find.text('再次确认删除'), findsOneWidget);
      expect(
        find.text('此操作不可在界面撤销。确定删除「喝水」？'),
        findsOneWidget,
      );
      await tester.tap(find.text('返回'));
      await tester.pumpAndSettle();
      expect(repo.visibleHabits.length, 1);

      // 再次走到第二步确认删除：软删除后列表与历史均不显示。
      await _dragLeft(tester, find.text('喝水'));
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认删除'));
      await _settleDb(tester, repo);
      expect(repo.visibleHabits, isEmpty);
      expect(repo.allCheckInRecords(), isEmpty);
      expect(find.text('已删除'), findsOneWidget);
      expect(find.text('喝水'), findsNothing);
      expect(sound.playCount, 0, reason: '删除不播放声音');
      await tester.runAsync(() => repo.flush());
    });

    testWidgets('设置页归档行：左滑编辑/删除、恢复提示、点击进入筛选历史', (tester) async {
      late HabitRepository repo;
      late Habit archived;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        archived = await repo.addHabit(
          name: '归档习惯',
          icon: Icons.star,
          color: Colors.orange,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.archiveHabit(archived.id);
        await repo.checkIn(archived, DateTime(2026, 12, 21));
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('已归档习惯（1）'), findsOneWidget);
      expect(find.text('归档习惯'), findsOneWidget);

      // 点击行主体 → P7 单习惯历史。
      await tester.tap(find.text('归档习惯'));
      await tester.pumpAndSettle();
      expect(find.text('历史记录'), findsOneWidget);
      expect(find.text('归档习惯'), findsOneWidget);
      expect(find.text('已归档'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 左滑出现 编辑 / 恢复 / 删除；编辑打开编辑页。
      await tester.ensureVisible(find.text('归档习惯'));
      await tester.pumpAndSettle();
      await _dragLeft(tester, find.text('归档习惯'));
      expect(find.text('编辑'), findsOneWidget);
      expect(find.text('删除'), findsOneWidget);
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      expect(find.text('编辑习惯'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // 行尾恢复按钮 → 已恢复。
      await tester.tap(find.widgetWithText(TextButton, '恢复').last);
      await _settleDb(tester, repo);
      expect(repo.activeHabits.single.id, archived.id);
      expect(find.text('已恢复'), findsOneWidget);

      // 重新归档后左滑删除走两步确认。
      await tester.runAsync(() async {
        await repo.archiveHabit(archived.id);
        await repo.flush();
      });
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('归档习惯'));
      await tester.pumpAndSettle();
      await _dragLeft(tester, find.text('归档习惯'));
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除「归档习惯」？'), findsOneWidget);
      await tester.tap(find.text('继续删除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认删除'));
      await _settleDb(tester, repo);
      expect(repo.archivedHabits, isEmpty);
      expect(repo.visibleHabits, isEmpty);
      expect(find.text('暂无归档习惯'), findsOneWidget);
      await tester.runAsync(() => repo.flush());
    });
  });

  group('F09/P10 设置页音效与备份预检', () {
    testWidgets('音效默认开启，关闭后持久化；导出说明与导入四项预检', (tester) async {
      late HabitRepository repo;
      late HabitDao dao;
      late String backupRaw;
      await tester.runAsync(() async {
        final db = await openTestDatabase();
        dao = HabitDao(db.db);
        repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
        await repo.load();
        // 另一个库生成 v3 备份，供导入预检。
        final source = await openTestRepository();
        final category = await source.addCategory('健康');
        final habit = await source.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          categoryId: category.id,
        );
        await source.checkIn(habit, DateTime(2026, 12, 21));
        await source.flush();
        backupRaw = await source.exportBackup();
        await source.flush();
        await repo.flush();
      });
      PackageInfo.setMockInitialValues(
        appName: '至千里',
        packageName: 'com.funny.habit.daily_habit',
        version: '9.9.9',
        buildNumber: '99',
        buildSignature: '',
      );
      final preview = TestSoundPlayer();
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: SettingsPage(previewPlayer: preview)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('习惯分类'), findsOneWidget);
      expect(find.text('打卡成功音效'), findsOneWidget);
      expect(find.text('开启后，打卡成功时播放一段短提示音'), findsOneWidget);
      expect(find.text('提示音'), findsOneWidget);
      expect(find.text('经典'), findsOneWidget);
      final soundSwitch = find.byKey(const ValueKey('sound-switch'));
      expect(tester.widget<SwitchListTile>(soundSwitch).value, isTrue);
      await tester.tap(soundSwitch);
      await _settleDb(tester, repo);
      expect(repo.soundEnabled, isFalse);
      late String? stored;
      await tester.runAsync(() async {
        stored = await dao.getMeta('sound_enabled');
      });
      expect(stored, '0');

      // 提示音选择弹窗：可选并试听，选择结果持久化。
      await tester.tap(find.byKey(const ValueKey('sound-select')));
      await tester.pumpAndSettle();
      expect(find.text('选择提示音'), findsOneWidget);
      expect(find.text('清脆'), findsOneWidget);
      expect(find.byKey(const ValueKey('sound-preview-chime')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sound-option-chime')));
      await _settleDb(tester, repo);
      expect(preview.playCount, greaterThanOrEqualTo(1));
      expect(repo.checkInSoundId, 'chime');
      expect(find.text('选择提示音'), findsNothing);
      expect(find.text('清脆'), findsOneWidget);
      late String? storedSound;
      await tester.runAsync(() async {
        storedSound = await dao.getMeta('check_in_sound');
      });
      expect(storedSound, 'chime');

      // 导出弹窗 v3 单向兼容说明。
      await tester.tap(find.text('导出备份'));
      await _settleDb(tester, repo);
      expect(
        find.text(
          '备份格式 v${BackupCodec.currentVersion}（包含分类、打卡日志、周期设置）。旧版本应用无法导入 v${BackupCodec.currentVersion} 备份。',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      // 导入弹窗说明与四项预检摘要（非空备份）。
      await tester.tap(find.text('导入备份'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('支持 v1 / v2 / v3 / v4 备份；导入前会先校验'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), backupRaw);
      await tester.tap(find.text('导入'));
      await tester.pumpAndSettle();
      expect(find.text('确认导入备份？'), findsOneWidget);
      expect(find.text('版本：v4'), findsOneWidget);
      expect(find.text('习惯数：1'), findsOneWidget);
      expect(find.text('打卡数：1'), findsOneWidget);
      expect(find.text('分类数：1'), findsOneWidget);
      expect(find.text('确认导入'), findsOneWidget);

      // 取消不修改数据。
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.activeHabits, isEmpty);

      // 再次导入并确认：恢复成功，本机音效开关保持开启。
      await tester.tap(find.text('导入备份'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), backupRaw);
      await tester.tap(find.text('导入'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认导入'));
      await _settleDb(tester, repo);
      expect(repo.activeHabits.single.name, '喝水');
      expect(repo.soundEnabled, isFalse);
      expect(find.text('导入成功'), findsOneWidget);

      // 关于内容收进弹窗：点击带箭头的入口后显示全部信息。
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('about-tile')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('关于至千里'), findsOneWidget);
      expect(find.text('反馈邮箱'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('about-tile')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'DayByDay · 版本 9.9.9+99 · 本地存储 · 数据仅保存在本机\n'
          '备份格式 v${BackupCodec.currentVersion} · 数据库 schema v${AppDatabase.version}',
        ),
        findsOneWidget,
      );
      expect(find.text('开发者'), findsOneWidget);
      expect(find.text('反馈邮箱'), findsOneWidget);
      expect(find.text('systg@163.com'), findsOneWidget);
      expect(find.text('微信号'), findsOneWidget);
      expect(find.text('Relightway'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(find.text('反馈邮箱'), findsNothing);
      await tester.runAsync(() => repo.flush());
    });
  });
}
