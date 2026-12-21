import 'dart:convert';

import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/db/migrator.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/settings_page.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart' show Colors, Icons, MaterialApp, TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart' show DatabaseException;

import 'test_utils.dart';

/// 第二批测试：覆盖阶段二新增接口与 UI 行为。

Map<String, dynamic> _v2Habit({
  String id = 'h1',
  String name = '习惯',
  List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
}) =>
    {
      'id': id,
      'name': name,
      'iconCodePoint': 0xe000,
      'colorValue': 0xFF6C8CFF,
      'weekdays': weekdays,
      'reminder': '',
      'note': '',
      'createdAtMs': 1000,
      'updatedAtMs': 2000,
      'archived': false,
      'rev': 1,
      'dirty': true,
      'deletedAt': null,
    };

Map<String, dynamic> _v2CheckIn({
  String id = 'c1',
  String habitId = 'h1',
  String date = '2026-12-21',
}) =>
    {
      'id': id,
      'habitId': habitId,
      'date': date,
      'createdAtMs': 1000,
      'updatedAtMs': 2000,
      'rev': 1,
      'dirty': true,
      'deletedAt': null,
    };

String _v2Raw({
  List<Map<String, dynamic>>? habits,
  List<Map<String, dynamic>>? checkIns,
}) =>
    jsonEncode({
      'version': 2,
      'data': {
        'habits': habits ?? <Map<String, dynamic>>[],
        'checkIns': checkIns ?? <Map<String, dynamic>>[],
        'meta': {'deviceId': 'test-device'},
      },
    });

Future<({HabitRepository repo, HabitDao dao, AppDatabase db})>
    _seededRepo() async {
  final db = await openTestDatabase();
  final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
  await repo.load();
  final habit = await repo.addHabit(
    name: '原有习惯',
    icon: Icons.flag,
    color: Colors.blue,
    weekdays: [1, 2, 3, 4, 5, 6, 7],
  );
  await repo.toggleCheckIn(habit, DateTime(2026, 12, 21));
  await repo.flush();
  return (repo: repo, dao: HabitDao(db.db), db: db);
}

void main() {
  group('previewBackup 只读预检', () {
    test('合法备份返回摘要且不修改数据库、缓存或通知', () async {
      final seeded = await _seededRepo();
      var notifications = 0;
      seeded.repo.addListener(() => notifications++);

      final preview = seeded.repo.previewBackup(
        _v2Raw(
          habits: [_v2Habit(id: 'new-h')],
          checkIns: [_v2CheckIn(id: 'new-c', habitId: 'new-h')],
        ),
        nowMs: 1000,
      );

      expect(preview.version, 2);
      expect(preview.habitCount, 1);
      expect(preview.checkInCount, 1);
      expect(preview.isEmpty, false);
      expect(notifications, 0);
      expect(seeded.repo.activeHabits.single.name, '原有习惯');
      expect((await seeded.dao.loadHabits()).length, 1);
      expect((await seeded.dao.loadCheckIns()).length, 1);
    });

    test('空 v2 备份预检返回 isEmpty=true', () async {
      final repo = await openTestRepository();
      final preview = repo.previewBackup(_v2Raw(), nowMs: 1000);
      expect(preview.version, 2);
      expect(preview.habitCount, 0);
      expect(preview.checkInCount, 0);
      expect(preview.isEmpty, true);
    });

    test('v1 备份预检返回 version=1', () async {
      final repo = await openTestRepository();
      final raw = jsonEncode({
        'version': 1,
        'data': {
          'habits': [
            {
              'id': 'v1-h',
              'name': '旧习惯',
              'weekdays': [1, 2],
              'createdAtMs': 1000,
              'updatedAtMs': 2000,
            },
          ],
          'checkIns': {
            'v1-h': ['2026-12-21'],
          },
        },
      });
      final preview = repo.previewBackup(raw, nowMs: 1000);
      expect(preview.version, 1);
      expect(preview.habitCount, 1);
      expect(preview.checkInCount, 1);
      expect(preview.isEmpty, false);
    });

    test('非法备份预检抛 FormatException 且不改数据', () async {
      final seeded = await _seededRepo();
      expect(
        () => seeded.repo.previewBackup('{}', nowMs: 1000),
        throwsA(isA<FormatException>()),
      );
      expect(seeded.repo.activeHabits.length, 1);
      expect((await seeded.dao.loadHabits()).length, 1);
    });
  });

  group('allowEmpty 空备份保护', () {
    test('allowEmpty=true 时合法空备份可以清空数据', () async {
      final seeded = await _seededRepo();
      var notifications = 0;
      seeded.repo.addListener(() => notifications++);

      await seeded.repo.restoreFromBackup(_v2Raw(), allowEmpty: true);

      expect(notifications, 1);
      expect(seeded.repo.activeHabits, isEmpty);
      expect(await seeded.dao.loadHabits(), isEmpty);
      expect(await seeded.dao.loadCheckIns(), isEmpty);
    });

    test('显式 allowEmpty=false 时空备份被拒绝', () async {
      final seeded = await _seededRepo();
      await expectLater(
        seeded.repo.restoreFromBackup(_v2Raw(), allowEmpty: false),
        throwsA(isA<FormatException>()),
      );
      expect(seeded.repo.activeHabits.single.name, '原有习惯');
      expect((await seeded.dao.loadHabits()).length, 1);
    });
  });

  group('currentStreak 非法 weekdays 防护', () {
    Habit habitWith(List<int> weekdays) => Habit(
          id: 'h1',
          name: '测试',
          iconCodePoint: 0,
          colorValue: 0,
          weekdays: weekdays,
          createdAtMs: 1000,
          updatedAtMs: 1000,
        );

    test('空 weekdays 安全返回 0', () async {
      final repo = await openTestRepository();
      expect(repo.currentStreak(habitWith([]), DateTime(2026, 12, 21)), 0);
    });

    test('越界或混合非法 weekdays 安全返回 0', () async {
      final repo = await openTestRepository();
      final today = DateTime(2026, 12, 21);
      expect(repo.currentStreak(habitWith([0]), today), 0);
      expect(repo.currentStreak(habitWith([8]), today), 0);
      expect(repo.currentStreak(habitWith([0, 8]), today), 0);
      expect(repo.currentStreak(habitWith([-1, 1]), today), 0);
    });

    test('已有打卡时非法 weekdays 仍立即返回 0', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      await repo.toggleCheckIn(habit, DateTime(2026, 12, 21));
      final today = DateTime(2026, 12, 21);

      expect(
        repo.currentStreak(habit.copyWith(weekdays: [0]), today),
        0,
      );
      expect(
        repo.currentStreak(habit.copyWith(weekdays: []), today),
        0,
      );
    });

    test('创建日前补卡仍计入连续天数', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final today = DateTime(2026, 12, 21);
      await repo.toggleCheckIn(habit, today);
      await repo.toggleCheckIn(
        habit,
        DateTime(today.year, today.month, today.day - 1),
      );
      await repo.toggleCheckIn(
        habit,
        DateTime(today.year, today.month, today.day - 2),
      );

      expect(repo.currentStreak(habit, today), 3);
    });
  });

  group('legacyMigrationError 旧数据迁移错误状态', () {
    String legacyWithWeekdays(Object? weekdays) => jsonEncode({
          'version': 1,
          'data': {
            'habits': [
              {
                'id': 'h1',
                'name': '旧习惯',
                'weekdays': weekdays,
                'createdAtMs': 1000,
                'updatedAtMs': 2000,
              },
            ],
            'checkIns': <String, List<String>>{},
          },
        });

    test('非法 weekdays 迁移失败后暴露错误状态且不写标记', () async {
      final db = await openTestDatabase();
      final legacy = FakeLegacyPrefs(legacyWithWeekdays([0]));
      final repo = HabitRepository(db, legacy: legacy);
      await repo.load();

      expect(repo.legacyMigrationError, isNotNull);
      expect(repo.legacyMigrationError, contains('旧数据仍保留，但尚未迁入当前数据库'));
      expect(await HabitDao(db.db).getMeta(Migrator.migratedKey), isNull);
      expect(repo.activeHabits, isEmpty);
      expect(legacy.raw, isNotNull);
    });

    test('空 weekdays 迁移失败后暴露错误状态', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(
        db,
        legacy: FakeLegacyPrefs(legacyWithWeekdays(<int>[])),
      );
      await repo.load();

      expect(repo.legacyMigrationError, contains('旧数据仍保留，但尚未迁入当前数据库'));
      expect(await HabitDao(db.db).getMeta(Migrator.migratedKey), isNull);
    });

    test('weekdays 为 null 时按旧兼容规则迁移为每天', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(
        db,
        legacy: FakeLegacyPrefs(legacyWithWeekdays(null)),
      );
      await repo.load();

      expect(repo.legacyMigrationError, isNull);
      expect(await HabitDao(db.db).getMeta(Migrator.migratedKey), '1');
      final habits = await HabitDao(db.db).loadHabits();
      expect(habits.single.weekdays, [1, 2, 3, 4, 5, 6, 7]);
    });

    test('无旧数据或迁移成功时错误状态为 null', () async {
      final emptyRepo = await openTestRepository();
      expect(emptyRepo.legacyMigrationError, isNull);

      final db = await openTestDatabase();
      final repo = HabitRepository(
        db,
        legacy: FakeLegacyPrefs(legacyWithWeekdays([1, 2, 3])),
      );
      await repo.load();
      expect(repo.legacyMigrationError, isNull);
      expect(await HabitDao(db.db).getMeta(Migrator.migratedKey), '1');
    });

    test('迁移数据库写入异常向上抛出且不写入错误状态', () async {
      final db = await openTestDatabase();
      await db.db.execute('''
        CREATE TRIGGER fail_checkin BEFORE INSERT ON check_ins
        BEGIN
          SELECT RAISE(ABORT, 'simulated failure');
        END
      ''');
      final legacy = FakeLegacyPrefs(jsonEncode({
        'version': 1,
        'data': {
          'habits': [
            {
              'id': 'h1',
              'name': '旧习惯',
              'weekdays': [1, 2, 3],
              'createdAtMs': 1000,
              'updatedAtMs': 2000,
            },
          ],
          'checkIns': {
            'h1': ['2026-12-21'],
          },
        },
      }));
      final repo = HabitRepository(db, legacy: legacy);

      await expectLater(repo.load(), throwsA(isA<DatabaseException>()));
      await db.db.execute('DROP TRIGGER fail_checkin');
      expect(repo.legacyMigrationError, isNull);
      expect(await HabitDao(db.db).getMeta(Migrator.migratedKey), isNull);
    });
  });

  group('设置页二次确认与迁移错误提示', () {
    testWidgets('合法空备份导入弹出确认框，取消后数据不变', (tester) async {
      final seeded = (await tester.runAsync(() async {
        final db = await openTestDatabase();
        final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
        await repo.load();
        final habit = await repo.addHabit(
          name: '原有习惯',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.toggleCheckIn(habit, DateTime(2026, 12, 21));
        await repo.flush();
        return repo;
      }))!;

      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: seeded,
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('导入备份'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _v2Raw());
      await tester.tap(find.text('导入'));
      await tester.pumpAndSettle();

      expect(find.text('确认清空数据？'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('继续导入'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(find.text('确认清空数据？'), findsNothing);
      expect(seeded.activeHabits.length, 1);
      expect(seeded.activeHabits.single.name, '原有习惯');
    });

    testWidgets('合法空备份导入确认后清空数据', (tester) async {
      final holder = (await tester.runAsync(() async {
        final db = await openTestDatabase();
        final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
        await repo.load();
        final habit = await repo.addHabit(
          name: '原有习惯',
          icon: Icons.flag,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.toggleCheckIn(habit, DateTime(2026, 12, 21));
        await repo.flush();
        return (repo: repo, dao: HabitDao(db.db));
      }))!;

      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: holder.repo,
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('导入备份'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _v2Raw());
      await tester.tap(find.text('导入'));
      await tester.pumpAndSettle();
      expect(find.text('确认清空数据？'), findsOneWidget);

      await tester.tap(find.text('继续导入'));
      await tester.runAsync(() => holder.repo.flush());
      await tester.pumpAndSettle();

      expect(holder.repo.activeHabits, isEmpty);
      final habits = await tester.runAsync(() => holder.dao.loadHabits());
      final checkIns = await tester.runAsync(() => holder.dao.loadCheckIns());
      expect(habits, isEmpty);
      expect(checkIns, isEmpty);
    });

    testWidgets('迁移失败时设置页显示旧数据保留提示', (tester) async {
      final repo = (await tester.runAsync(() async {
        final db = await openTestDatabase();
        final legacy = FakeLegacyPrefs(jsonEncode({
          'version': 1,
          'data': {
            'habits': [
              {
                'id': 'h1',
                'name': '旧习惯',
                'weekdays': [0],
                'createdAtMs': 1000,
                'updatedAtMs': 2000,
              },
            ],
            'checkIns': <String, List<String>>{},
          },
        }));
        final repo = HabitRepository(db, legacy: legacy);
        await repo.load();
        return repo;
      }))!;

      expect(repo.legacyMigrationError, isNotNull);
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('旧数据仍保留，但尚未迁入当前数据库'),
        findsOneWidget,
      );
    });
  });
}
