import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/habit_edit_page.dart';
import 'package:daily_habit/pages/home_page.dart';
import 'package:daily_habit/pages/precheck_page.dart';
import 'package:daily_habit/services/sound_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:daily_habit/utils/date_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

class FakeSoundPlayer implements SoundPlayer {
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

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.dragUntilVisible(
    finder,
    find.byType(ListView),
    const Offset(0, -250),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('F01/F02/F04/F06 习惯编辑页', () {
    testWidgets('分类选择、图标弹层、三个开关与默认鼓励语保存', (tester) async {
      late HabitRepository repo;
      late String categoryId;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        final category = await repo.addCategory('健康');
        categoryId = category.id;
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: HabitEditPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '晨间喝水');
      await tester.pump();
      await tester.tap(find.text('健康'));
      await tester.pumpAndSettle();

      // P3 图标选择弹层：6 个分类页签，网格选中后关闭并更新当前图标。
      await tester.tap(find.byKey(const ValueKey('icon-picker-button')));
      await tester.pumpAndSettle();
      expect(find.text('选择图标'), findsOneWidget);
      for (final group in kHabitIconGroups) {
        expect(find.text(group.name), findsOneWidget);
      }
      expect(find.text('预览'), findsOneWidget);
      await tester.tap(find.text('运动放松'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('icon-${Icons.spa.codePoint}')),
      );
      await tester.pumpAndSettle();
      expect(find.text('选择图标'), findsNothing);
      expect(find.byIcon(Icons.spa), findsWidgets);

      // 打卡前详情：开启后出现多行输入框 500 字上限。
      final precheckSwitch = find.byKey(const ValueKey('precheck-switch'));
      await _scrollTo(tester, precheckSwitch);
      expect(find.text('打卡前显示详情'), findsOneWidget);
      await tester.tap(precheckSwitch);
      await tester.pumpAndSettle();
      final precheckField = find.byKey(const ValueKey('precheck-field'));
      expect(precheckField, findsOneWidget);
      expect(tester.widget<TextField>(precheckField).maxLength, 500);
      await tester.enterText(precheckField, '先喝一杯温水，再开始今天的计划');
      await tester.pump();

      // 打卡后日志开关：默认关。
      final postSwitch = find.byKey(const ValueKey('post-note-switch'));
      await _scrollTo(tester, postSwitch);
      expect(find.text('打卡完成后填写日志'), findsOneWidget);
      expect(find.text('打卡成功后会弹出日志输入框，可跳过'), findsOneWidget);
      await tester.tap(postSwitch);
      await tester.pumpAndSettle();

      // 鼓励语：开启后预填默认句，最多 60 字。
      final encouragementSwitch =
          find.byKey(const ValueKey('encouragement-switch'));
      await _scrollTo(tester, encouragementSwitch);
      expect(find.text('显示鼓励语'), findsOneWidget);
      await tester.tap(encouragementSwitch);
      await tester.pumpAndSettle();
      final encouragementField =
          find.byKey(const ValueKey('encouragement-field'));
      expect(encouragementField, findsOneWidget);
      final encouragementWidget =
          tester.widget<TextField>(encouragementField);
      expect(encouragementWidget.maxLength, 60);
      expect(
        encouragementWidget.controller!.text,
        '每天一小步，也是在前进。',
      );

      await _scrollTo(tester, find.text('创建习惯'));
      await tester.tap(find.text('创建习惯'));
      await _settleDb(tester, repo);

      final habit = repo.activeHabits.single;
      expect(habit.name, '晨间喝水');
      expect(habit.categoryId, categoryId);
      expect(habit.iconCodePoint, Icons.spa.codePoint);
      expect(habit.precheckEnabled, isTrue);
      expect(habit.precheckContent, '先喝一杯温水，再开始今天的计划');
      expect(habit.postNoteEnabled, isTrue);
      expect(habit.encouragementEnabled, isTrue);
      expect(habit.encouragementText, '每天一小步，也是在前进。');
      await tester.runAsync(() => repo.flush());
    });

    testWidgets('打卡前详情为空和鼓励语清空时阻止保存并提示', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: HabitEditPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '校验测试');
      await tester.pump();

      final precheckSwitch = find.byKey(const ValueKey('precheck-switch'));
      await _scrollTo(tester, precheckSwitch);
      await tester.tap(precheckSwitch);
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text('创建习惯'));
      await tester.tap(find.text('创建习惯'));
      await tester.pumpAndSettle();
      expect(find.text('开启打卡前详情时必须填写内容'), findsOneWidget);
      expect(repo.activeHabits, isEmpty);

      // 补上详情内容，清空默认鼓励语后保存也被阻止。
      final precheckField = find.byKey(const ValueKey('precheck-field'));
      await _scrollTo(tester, precheckField);
      await tester.enterText(precheckField, '详情');
      await tester.pump();
      final encouragementSwitch =
          find.byKey(const ValueKey('encouragement-switch'));
      await _scrollTo(tester, encouragementSwitch);
      await tester.tap(encouragementSwitch);
      await tester.pumpAndSettle();
      final encouragementField =
          find.byKey(const ValueKey('encouragement-field'));
      await _scrollTo(tester, encouragementField);
      await tester.enterText(encouragementField, '   ');
      await tester.pump();
      await _scrollTo(tester, find.text('创建习惯'));
      await tester.tap(find.text('创建习惯'));
      await tester.pumpAndSettle();
      expect(find.text('开启鼓励语时必须填写内容'), findsOneWidget);
      expect(repo.activeHabits, isEmpty);
      await tester.runAsync(() => repo.flush());
    });

    testWidgets('编辑已有习惯时展示历史打卡入口并保留已存内容', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '旧习惯',
          icon: Icons.spa,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          precheckEnabled: true,
          precheckContent: '旧详情',
          encouragementEnabled: true,
          encouragementText: '继续加油',
        );
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HabitEditPage(habit: habit)),
        ),
      );
      await tester.pumpAndSettle();
      final precheckField = find.byKey(const ValueKey('precheck-field'));
      await _scrollTo(tester, precheckField);
      expect(
        tester.widget<TextField>(precheckField).controller!.text,
        '旧详情',
      );
      final encouragementField =
          find.byKey(const ValueKey('encouragement-field'));
      await _scrollTo(tester, encouragementField);
      expect(
        tester.widget<TextField>(encouragementField).controller!.text,
        '继续加油',
      );
      await _scrollTo(tester, find.text('历史打卡'));
      expect(find.text('历史打卡'), findsOneWidget);
      await tester.runAsync(() => repo.flush());
    });
  });

  group('F04 打卡前详情页', () {
    Habit makeHabit({
      bool precheck = true,
      String content = '先喝一杯温水',
      bool encouragement = true,
    }) =>
        Habit(
          id: 'h1',
          name: '早起',
          iconCodePoint: Icons.flag.codePoint,
          colorValue: 0xFF6C8CFF,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          createdAtMs: 0,
          updatedAtMs: 0,
          precheckEnabled: precheck,
          precheckContent: content,
          encouragementEnabled: encouragement,
          encouragementText: '鼓励语不应出现',
        );

    testWidgets('展示标题、习惯、日期与详情，不显示鼓励语；取消返回 false', (tester) async {
      bool? result;
      final habit = makeHabit();
      final day = DateTime(2026, 12, 21);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => PrecheckPage(habit: habit, day: day),
                      ),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(find.text('打卡前'), findsOneWidget);
      expect(find.text('早起'), findsOneWidget);
      expect(find.text('12月21日 周一'), findsOneWidget);
      expect(find.text('先喝一杯温水'), findsOneWidget);
      expect(find.text('鼓励语不应出现'), findsNothing);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('详情为空时显示占位；完成打卡返回 true', (tester) async {
      bool? result;
      final habit = makeHabit(content: '', encouragement: false);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => PrecheckPage(
                          habit: habit,
                          day: DateTime(2026, 12, 21),
                        ),
                      ),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(find.text('完成下面的打卡'), findsOneWidget);
      await tester.tap(find.text('完成打卡'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });

  group('F04/F05/F06 今日页打卡流程', () {
    testWidgets('打卡前取消不打卡不播声音；完成打卡播声音并提示鼓励语', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      final sound = FakeSoundPlayer();
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '早起',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          precheckEnabled: true,
          precheckContent: '先喝一杯温水',
          encouragementEnabled: true,
          encouragementText: '每天一小步，也是在前进。',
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

      await tester.tap(find.text('早起'));
      await tester.pumpAndSettle();
      expect(find.text('打卡前'), findsOneWidget);
      expect(find.text('每天一小步，也是在前进。'), findsNothing);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(repo.isChecked(habit, DateTime.now()), isFalse);
      expect(sound.playCount, 0);

      // 开启音效后完成打卡。
      await tester.runAsync(() async {
        await repo.setSoundEnabled(true);
        await repo.flush();
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('早起'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('完成打卡'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();

      expect(repo.isChecked(habit, DateTime.now()), isTrue);
      expect(sound.playCount, 1);
      expect(find.text('打卡成功，每天一小步，也是在前进。'), findsNothing);
      expect(find.text('今天的习惯都完成了'), findsOneWidget);
      await tester.runAsync(() => repo.flush());
    });

    testWidgets('日志保存、完成详情编辑、撤销、重打预填旧备注、跳过不改备注', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      final sound = FakeSoundPlayer();
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '阅读',
          icon: Icons.menu_book,
          color: Colors.green,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          postNoteEnabled: true,
          encouragementEnabled: true,
          encouragementText: '每天一小步，也是在前进。',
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

      // 打卡成功 → 立即播一次声音 → 弹 P5 日志弹层。
      await tester.tap(find.text('阅读'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认打卡'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(sound.playCount, 1);
      expect(find.text('打卡成功'), findsOneWidget);
      expect(find.text('阅读 · 周${kWeekdayNames[DateTime.now().weekday - 1]}'), findsOneWidget);
      expect(find.text('每天一小步，也是在前进。'), findsOneWidget);
      final noteField = find.byType(TextField).last;
      expect(tester.widget<TextField>(noteField).maxLength, 500);
      await tester.enterText(noteField, '今天状态不错');
      await tester.tap(find.text('保存'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();

      expect(sound.playCount, 1, reason: '保存日志不再播放声音');
      expect(repo.noteFor(habit, DateTime.now()), '今天状态不错');
      expect(find.text('已完成，已移入已完成列表'), findsNothing);
      final doneAtBefore = repo.checkInFor(habit, DateTime.now())!.completedAtMs;

      // 切到已完成页签；卡片显示鼓励语与完成时间。
      await tester.tap(find.text('已完成'));
      await tester.pumpAndSettle();
      expect(find.text('每天一小步，也是在前进。'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^完成 \d{2}:\d{2}$')), findsOneWidget);

      // P6 完成详情：编辑日志不改 completed_at。
      await tester.tap(find.text('阅读'));
      await tester.pumpAndSettle();
      expect(find.text('打卡日志'), findsOneWidget);
      expect(find.text('今天状态不错'), findsOneWidget);
      expect(find.text('撤销打卡'), findsOneWidget);
      expect(find.text('历史记录'), findsWidgets);
      await tester.tap(find.text('编辑日志'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '新日志');
      await tester.tap(find.text('保存'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(find.text('新日志'), findsOneWidget);
      expect(repo.noteFor(habit, DateTime.now()), '新日志');
      expect(
        repo.checkInFor(habit, DateTime.now())!.completedAtMs,
        doneAtBefore,
      );

      // 撤销：确认文案精确，撤销不播声音并回到待完成。
      await tester.tap(find.text('撤销打卡'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(find.text('撤销 ${now.month}月${now.day}日 的打卡？'), findsOneWidget);
      expect(
        find.text('撤销后该习惯会回到待完成列表。已填写的日志会保留。'),
        findsOneWidget,
      );
      await tester.tap(find.text('撤销'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(sound.playCount, 1, reason: '撤销不播放声音');
      expect(repo.isChecked(habit, DateTime.now()), isFalse);
      expect(find.text('已撤销，已回到待完成'), findsNothing, reason: '撤销后不显示会遮挡页面的提示栏');
      expect(find.text('阅读'), findsOneWidget);

      // 重新打卡：事务成功播一次，日志弹层预填旧备注；跳过不改备注。
      await tester.tap(find.text('阅读'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认打卡'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(sound.playCount, 2);
      expect(find.text('打卡成功'), findsOneWidget);
      final prefilled = tester.widget<TextField>(find.byType(TextField).last);
      expect(prefilled.controller!.text, '新日志');
      await tester.tap(find.text('跳过'));
      await tester.pump();
      await tester.runAsync(() => repo.flush());
      await tester.pumpAndSettle();
      expect(sound.playCount, 2, reason: '跳过不再播放声音');
      expect(repo.noteFor(habit, DateTime.now()), '新日志');
      await tester.runAsync(() => repo.flush());
    });
  });
}
