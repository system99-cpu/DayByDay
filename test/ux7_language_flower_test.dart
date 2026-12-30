import 'package:daily_habit/l10n/app_localizations.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/home_page.dart';
import 'package:daily_habit/pages/settings_page.dart';
import 'package:daily_habit/services/sound_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_utils.dart';

class _FakeSound extends SoundPlayer {
  @override
  Future<void> playSuccess() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UX7 语言切换', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocaleController.instance.setLanguage(AppLanguage.zh);
    });

    testWidgets('设置页可切换中文与英文', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.flush();
      });
      PackageInfo.setMockInitialValues(
        appName: '至千里',
        packageName: 'com.funny.habit.daily_habit',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '',
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('语言'), findsOneWidget);

      await tester.tap(find.text('语言'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Habits'), findsOneWidget);

      await tester.tap(find.text('Language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chinese'));
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      await tester.runAsync(() => repo.flush());
    });
  });

  group('UX7 打卡小红花', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await LocaleController.instance.setLanguage(AppLanguage.zh);
    });

    testWidgets('第 N 次打卡弹出 N 朵花并显示鼓励语，完成时祝贺', (tester) async {
      late HabitRepository repo;
      late Habit habit;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        habit = await repo.addHabit(
          name: '喝水',
          icon: Icons.water_drop,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
          encouragementEnabled: true,
          encouragementText: '加油，坚持就是胜利',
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

      Future<void> doCheckin(int expectedCount) async {
        await tester.tap(find.text('喝水'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('确认打卡'));
        await tester.pumpAndSettle();
        // 等待真实异步的数据库写入完成（CI 负载高时固定等待可能不够）。
        await tester.runAsync(() async {
          final today = DateTime.now();
          for (var i = 0;
              i < 250 && repo.checkInCount(habit, today) < expectedCount;
              i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }

      // 第 1 次
      await doCheckin(1);
      expect(find.byIcon(Icons.local_florist, skipOffstage: false), findsOneWidget);
      expect(find.text('加油，坚持就是胜利'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // 第 2 次
      await doCheckin(2);
      expect(find.byIcon(Icons.local_florist, skipOffstage: false), findsNWidgets(2));
      expect(find.textContaining('全部完成'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // 第 3 次
      await doCheckin(3);
      expect(find.byIcon(Icons.local_florist, skipOffstage: false), findsNWidgets(3));
      expect(find.textContaining('全部完成'), findsOneWidget);
      expect(find.text('加油，坚持就是胜利'), findsOneWidget);
      await tester.runAsync(() => repo.flush());
    });
  });
}
