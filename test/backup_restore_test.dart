import 'dart:convert';

import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/backup_codec.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/db/migrator.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' show DatabaseException;

import 'test_utils.dart';

/// 第一批测试：只使用当前已经存在的接口。
/// 目标：在修改业务代码前，让针对已证实缺陷的断言真实失败。

Map<String, dynamic> _v1Habit({
  String id = 'h1',
  String name = '习惯',
  Object? weekdays = const [1, 2, 3, 4, 5, 6, 7],
}) =>
    {
      'id': id,
      'name': name,
      'weekdays': weekdays,
      'createdAtMs': 1000,
      'updatedAtMs': 2000,
    };

String _v1Envelope({
  List<Map<String, dynamic>>? habits,
  Object? checkIns = const <String, List<String>>{},
  bool includeHabits = true,
  bool includeCheckIns = true,
  bool includeVersion = true,
  Object? version = 1,
}) {
  return jsonEncode({
    if (includeVersion) 'version': version,
    'data': {
      if (includeHabits) 'habits': habits ?? <Map<String, dynamic>>[],
      if (includeCheckIns) 'checkIns': checkIns,
    },
  });
}

String _v1Flat({
  required List<Map<String, dynamic>> habits,
  Object? checkIns = const <String, List<String>>{},
  bool includeVersion = false,
  Object? version = 1,
}) {
  return jsonEncode({
    if (includeVersion) 'version': version,
    'habits': habits,
    'checkIns': checkIns,
  });
}

Map<String, dynamic> _v2Habit({
  String id = 'h1',
  String name = '习惯',
  List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
  bool archived = false,
  int? deletedAt,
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
      'archived': archived,
      'rev': 1,
      'dirty': true,
      'deletedAt': deletedAt,
    };

Map<String, dynamic> _v2CheckIn({
  String id = 'c1',
  String habitId = 'h1',
  String date = '2026-12-21',
  int? deletedAt,
}) =>
    {
      'id': id,
      'habitId': habitId,
      'date': date,
      'createdAtMs': 1000,
      'updatedAtMs': 2000,
      'rev': 1,
      'dirty': true,
      'deletedAt': deletedAt,
    };

String _v2Raw({
  List<Map<String, dynamic>>? habits,
  List<Map<String, dynamic>>? checkIns,
}) {
  return jsonEncode({
    'version': 2,
    'data': {
      'habits': habits ?? <Map<String, dynamic>>[],
      'checkIns': checkIns ?? <Map<String, dynamic>>[],
      'meta': {'deviceId': 'test-device'},
    },
  });
}

void _expectParseRejected(String raw) {
  expect(
    () => BackupCodec.parse(raw, nowMs: 1000),
    throwsA(isA<FormatException>()),
    reason: raw,
  );
}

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

Future<void> _expectSeededDataUnchanged(
  HabitRepository repo,
  HabitDao dao,
) async {
  expect(repo.activeHabits.length, 1);
  expect(repo.activeHabits.single.name, '原有习惯');
  expect(
    repo.isChecked(repo.activeHabits.single, DateTime(2026, 12, 21)),
    true,
  );
  expect((await dao.loadHabits()).length, 1);
  expect((await dao.loadCheckIns()).length, 1);
}

Habit _habitWithWeekdays(List<int> weekdays) => Habit(
      id: 'h1',
      name: '测试',
      iconCodePoint: 0,
      colorValue: 0,
      weekdays: weekdays,
      createdAtMs: 1000,
      updatedAtMs: 1000,
    );

void main() {
  group('v1 旧格式兼容（锁定现有解析器已接受的形式）', () {
    test('显式 version=1 的扁平格式可导入', () async {
      final repo = await openTestRepository();
      await repo.restoreFromBackup(_v1Flat(
        includeVersion: true,
        version: 1,
        habits: [_v1Habit(id: 'flat-1')],
        checkIns: {
          'flat-1': ['2026-12-21'],
        },
      ));
      expect(repo.activeHabits.single.id, 'flat-1');
      expect(
        repo.isChecked(repo.activeHabits.single, DateTime(2026, 12, 21)),
        true,
      );
    });

    test('无 version、无 data 的扁平格式可导入', () async {
      final repo = await openTestRepository();
      await repo.restoreFromBackup(_v1Flat(
        habits: [_v1Habit(id: 'flat-2')],
        checkIns: {
          'flat-2': ['2026-12-21'],
        },
      ));
      expect(repo.activeHabits.single.id, 'flat-2');
      expect(
        repo.isChecked(repo.activeHabits.single, DateTime(2026, 12, 21)),
        true,
      );
    });

    test('显式 version=1 的信封格式可导入', () async {
      final repo = await openTestRepository();
      await repo.restoreFromBackup(_v1Envelope(
        habits: [_v1Habit(id: 'env-1')],
        checkIns: {
          'env-1': ['2026-12-21'],
        },
      ));
      expect(repo.activeHabits.single.id, 'env-1');
    });
  });

  group('备份结构、版本与字段校验', () {
    test('拒绝空对象 {}', () {
      _expectParseRejected('{}');
    });

    test('拒绝未知版本 4', () {
      _expectParseRejected(_v1Envelope(version: 4));
    });

    test('拒绝字符串类型版本', () {
      _expectParseRejected(_v1Envelope(version: '2'));
    });

    test('拒绝 v2 的 data 为数组', () {
      _expectParseRejected(jsonEncode({
        'version': 2,
        'data': [],
      }));
    });

    test('拒绝 v2 缺少 habits', () {
      _expectParseRejected(_v1Envelope(
        includeHabits: false,
        version: 2,
        checkIns: [],
      ));
    });

    test('拒绝 v2 缺少 checkIns', () {
      _expectParseRejected(_v1Envelope(
        includeCheckIns: false,
        version: 2,
        habits: [_v2Habit()],
      ));
    });

    test('拒绝 v2 扁平格式（无 data）', () {
      _expectParseRejected(jsonEncode({
        'version': 2,
        'habits': [_v1Habit()],
        'checkIns': <String, List<String>>{},
      }));
    });

    test('拒绝缺少 checkIns 的扁平旧格式', () {
      _expectParseRejected(jsonEncode({
        'habits': [_v1Habit()],
      }));
    });

    test('拒绝缺少必要结构的 v1 信封', () {
      _expectParseRejected(jsonEncode({
        'version': 1,
        'data': <String, dynamic>{},
      }));
    });

    test('拒绝 v1 缺失 name', () {
      final habit = _v1Habit()..remove('name');
      _expectParseRejected(_v1Envelope(habits: [habit]));
    });

    test('拒绝 v1 空 name', () {
      _expectParseRejected(_v1Envelope(habits: [_v1Habit(name: '')]));
    });

    test('拒绝 v1 缺失 weekdays', () {
      final habit = _v1Habit()..remove('weekdays');
      _expectParseRejected(_v1Envelope(habits: [habit]));
    });

    test('v1 weekdays 重复值归一化去重排序', () {
      final parsed = BackupCodec.parse(
        _v1Envelope(habits: [_v1Habit(weekdays: [2, 1, 1])]),
        nowMs: 1000,
      );
      expect(parsed.habits.single.weekdays, [1, 2]);
    });

    test('Habit.fromJson 拒绝空 weekdays', () {
      expect(
        () => Habit.fromJson({
          'id': 'h1',
          'name': '习惯',
          'weekdays': <int>[],
          'createdAtMs': 1000,
          'updatedAtMs': 1000,
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('Habit.fromJson 拒绝越界 weekdays', () {
      expect(
        () => Habit.fromJson({
          'id': 'h1',
          'name': '习惯',
          'weekdays': [8],
          'createdAtMs': 1000,
          'updatedAtMs': 1000,
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('Habit.fromJson 拒绝缺失 weekdays', () {
      expect(
        () => Habit.fromJson({
          'id': 'h1',
          'name': '习惯',
          'createdAtMs': 1000,
          'updatedAtMs': 1000,
        }),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('拒绝 weekdays 非法值', () {
    final cases = <String, Object?>{
      '含 0': [0],
      '含 8': [8],
      '含 0 和 1': [0, 1],
      '空数组': <int>[],
      '非整数': ['1'],
    };
    cases.forEach((label, weekdays) {
      test(label, () {
        _expectParseRejected(
          _v1Envelope(habits: [_v1Habit(weekdays: weekdays)]),
        );
      });
    });
  });

  group('拒绝重复数据与孤儿打卡', () {
    test('拒绝重复习惯 id（v1）', () {
      _expectParseRejected(_v1Envelope(
        habits: [_v1Habit(id: 'dup'), _v1Habit(id: 'dup')],
      ));
    });

    test('拒绝重复习惯 id（v2）', () {
      _expectParseRejected(_v2Raw(
        habits: [_v2Habit(id: 'dup'), _v2Habit(id: 'dup')],
      ));
    });

    test('拒绝重复打卡 id（v1 数组）', () {
      _expectParseRejected(_v1Envelope(
        habits: [_v1Habit(id: 'h1')],
        checkIns: [
          {'id': 'c1', 'habitId': 'h1', 'date': '2026-12-20'},
          {'id': 'c1', 'habitId': 'h1', 'date': '2026-12-21'},
        ],
      ));
    });

    test('拒绝重复打卡 id（v2）', () {
      _expectParseRejected(_v2Raw(
        habits: [_v2Habit(id: 'h1')],
        checkIns: [
          _v2CheckIn(id: 'c1', date: '2026-12-20'),
          _v2CheckIn(id: 'c1', date: '2026-12-21'),
        ],
      ));
    });

    test('拒绝重复 (habitId, date)（v1 数组）', () {
      _expectParseRejected(_v1Envelope(
        habits: [_v1Habit(id: 'h1')],
        checkIns: [
          {'id': 'c1', 'habitId': 'h1', 'date': '2026-12-21'},
          {'id': 'c2', 'habitId': 'h1', 'date': '2026-12-21'},
        ],
      ));
    });

    test('拒绝重复 (habitId, date)（v1 map）', () {
      _expectParseRejected(_v1Envelope(
        habits: [_v1Habit(id: 'h1')],
        checkIns: {
          'h1': ['2026-12-21', '2026-12-21'],
        },
      ));
    });

    test('拒绝重复 (habitId, date)（v2）', () {
      _expectParseRejected(_v2Raw(
        habits: [_v2Habit(id: 'h1')],
        checkIns: [
          _v2CheckIn(id: 'c1'),
          _v2CheckIn(id: 'c2'),
        ],
      ));
    });

    test('拒绝孤儿打卡（v1 map）', () {
      _expectParseRejected(_v1Envelope(
        habits: [_v1Habit(id: 'h1')],
        checkIns: {
          'missing-habit': ['2026-12-21'],
        },
      ));
    });

    test('拒绝孤儿打卡（v2 数组）', () {
      _expectParseRejected(_v2Raw(
        habits: [_v2Habit(id: 'h1')],
        checkIns: [_v2CheckIn(habitId: 'missing-habit')],
      ));
    });
  });

  group('checkIn.date 日期合法性', () {
    final invalidDates = [
      '2026-02-30',
      '2025-02-29',
      '2026-13-01',
      '2026-2-3',
      '2026/12/21',
    ];
    for (final date in invalidDates) {
      test('拒绝无效日期 $date（v1 map）', () {
        _expectParseRejected(_v1Envelope(
          habits: [_v1Habit(id: 'h1')],
          checkIns: {
            'h1': [date],
          },
        ));
      });
    }

    test('拒绝无效日期 2026-02-30（v2）', () {
      _expectParseRejected(_v2Raw(
        habits: [_v2Habit(id: 'h1')],
        checkIns: [_v2CheckIn(date: '2026-02-30')],
      ));
    });

    test('接受合法闰年日期 2024-02-29', () {
      final parsed = BackupCodec.parse(
        _v1Envelope(
          habits: [_v1Habit(id: 'h1')],
          checkIns: {
            'h1': ['2024-02-29'],
          },
        ),
        nowMs: 1000,
      );
      expect(parsed.checkIns.single.dateKey, '2024-02-29');
    });
  });

  group('v1 删除状态与合法 v2 回归', () {
    test('v1 deleted:true 恢复为 tombstone 且其打卡可保留', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final dao = HabitDao(db.db);
      final deletedHabit = _v1Habit(id: 'h1')..['deleted'] = true;

      await repo.restoreFromBackup(_v1Envelope(
        habits: [deletedHabit],
        checkIns: {
          'h1': ['2026-12-21'],
        },
      ));

      expect(repo.activeHabits, isEmpty);
      final stored = await dao.loadHabits();
      expect(stored.single.deletedAtMs, isNotNull);
      expect((await dao.loadCheckIns()).length, 1);
    });

    test('合法 v2 备份正常恢复并保留归档、删除状态', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final dao = HabitDao(db.db);

      await repo.restoreFromBackup(_v2Raw(
        habits: [
          _v2Habit(id: 'active-h'),
          _v2Habit(id: 'archived-h', name: '归档', archived: true),
          _v2Habit(id: 'deleted-h', name: '已删', deletedAt: 5000),
        ],
        checkIns: [
          _v2CheckIn(id: 'c1', habitId: 'active-h'),
          _v2CheckIn(
            id: 'c2',
            habitId: 'archived-h',
            date: '2026-12-20',
          ),
          _v2CheckIn(
            id: 'c3',
            habitId: 'deleted-h',
            date: '2026-12-19',
          ),
        ],
      ));

      expect(repo.activeHabits.map((h) => h.id), ['active-h']);
      expect(repo.archivedHabits.single.id, 'archived-h');
      final stored = await dao.loadHabits();
      expect(
        stored.firstWhere((h) => h.id == 'deleted-h').deletedAtMs,
        5000,
      );
      expect((await dao.loadCheckIns()).length, 3);
    });
  });

  group('整份备份被拒绝时数据与缓存不变', () {
    test('导入 {} 被拒绝，数据库、缓存与通知均不变', () async {
      final seeded = await _seededRepo();
      var notifications = 0;
      seeded.repo.addListener(() => notifications++);

      await expectLater(
        seeded.repo.restoreFromBackup('{}'),
        throwsA(isA<FormatException>()),
      );

      await _expectSeededDataUnchanged(seeded.repo, seeded.dao);
      expect(notifications, 0);
    });

    test('导入未知版本被拒绝，数据库与缓存不变', () async {
      final seeded = await _seededRepo();

      await expectLater(
        seeded.repo.restoreFromBackup(_v1Envelope(version: 4)),
        throwsA(isA<FormatException>()),
      );

      await _expectSeededDataUnchanged(seeded.repo, seeded.dao);
    });
  });

  group('空备份（当前接口）与事务回滚', () {
    test('合法空备份不带 allowEmpty 时恢复必须拒绝且保持原数据', () async {
      final seeded = await _seededRepo();
      var notifications = 0;
      seeded.repo.addListener(() => notifications++);

      await expectLater(
        seeded.repo.restoreFromBackup(_v2Raw()),
        throwsA(isA<FormatException>()),
      );

      await _expectSeededDataUnchanged(seeded.repo, seeded.dao);
      expect(notifications, 0);
    });

    test('恢复过程中数据库异常回滚，原数据与缓存不变', () async {
      final seeded = await _seededRepo();
      await seeded.db.db.execute('''
        CREATE TRIGGER fail_restore BEFORE INSERT ON check_ins
        BEGIN
          SELECT RAISE(ABORT, 'simulated failure');
        END
      ''');

      await expectLater(
        seeded.repo.restoreFromBackup(_v2Raw(
          habits: [_v2Habit(id: 'new-h', name: '新习惯')],
          checkIns: [_v2CheckIn(id: 'new-c', habitId: 'new-h')],
        )),
        throwsA(isA<DatabaseException>()),
      );
      await seeded.db.db.execute('DROP TRIGGER fail_restore');

      await _expectSeededDataUnchanged(seeded.repo, seeded.dao);
    });
  });

  group('展示与统计对非法 weekdays 的防护（现有接口）', () {
    test('scheduleLabel 对越界 weekdays 不抛异常', () {
      final habit = _habitWithWeekdays([8]);
      expect(() => habit.scheduleLabel, returnsNormally);
      expect(habit.scheduleLabel, '频率异常');
    });

    test('scheduleLabel 对空 weekdays 返回安全文案', () {
      expect(_habitWithWeekdays([]).scheduleLabel, '未设置');
    });
  });

  group('Migrator 旧数据迁移边界（现有接口）', () {
    String legacyRaw({
      required Map<String, dynamic> habit,
      Object? checkIns = const <String, List<String>>{},
    }) {
      return jsonEncode({
        'version': 1,
        'data': {
          'habits': [habit],
          'checkIns': checkIns,
        },
      });
    }

    test('Migrator 拒绝 weekdays 含 0：不写数据、不写完成标记、保留旧数据', () async {
      final db = await openTestDatabase();
      final legacy = FakeLegacyPrefs(legacyRaw(
        habit: _v1Habit()..['weekdays'] = [0],
      ));
      final repo = HabitRepository(db, legacy: legacy);
      await repo.load();
      final dao = HabitDao(db.db);

      expect(repo.activeHabits, isEmpty);
      expect(await dao.loadHabits(), isEmpty);
      expect(await dao.loadCheckIns(), isEmpty);
      expect(await dao.getMeta(Migrator.migratedKey), isNull);
      expect(legacy.raw, isNotNull);
    });

    test('Migrator 拒绝空 weekdays：不静默改成每天', () async {
      final db = await openTestDatabase();
      final legacy = FakeLegacyPrefs(legacyRaw(
        habit: _v1Habit()..['weekdays'] = <int>[],
      ));
      final repo = HabitRepository(db, legacy: legacy);
      await repo.load();
      final dao = HabitDao(db.db);

      expect(repo.activeHabits, isEmpty);
      expect(await dao.loadHabits(), isEmpty);
      expect(await dao.getMeta(Migrator.migratedKey), isNull);
      expect(legacy.raw, isNotNull);
    });

    test('Migrator 兼容：缺失 weekdays 仍按旧规则默认每天', () async {
      final db = await openTestDatabase();
      final habit = _v1Habit()..remove('weekdays');
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(legacyRaw(
        habit: habit,
      )));
      await repo.load();
      final dao = HabitDao(db.db);
      final stored = await dao.loadHabits();

      expect(stored.single.weekdays, [1, 2, 3, 4, 5, 6, 7]);
      expect(await dao.getMeta(Migrator.migratedKey), '1');
    });

    test('Migrator 兼容：deleted:true 继续按旧规则转 tombstone', () async {
      final db = await openTestDatabase();
      final habit = _v1Habit()..['deleted'] = true;
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(legacyRaw(
        habit: habit,
      )));
      await repo.load();
      final dao = HabitDao(db.db);
      final stored = await dao.loadHabits();

      expect(repo.activeHabits, isEmpty);
      expect(stored.single.deletedAtMs, isNotNull);
      expect(await dao.getMeta(Migrator.migratedKey), '1');
    });

    test('repo.load 对迁移数据库写入异常向上抛出', () async {
      final db = await openTestDatabase();
      await db.db.execute('''
        CREATE TRIGGER fail_checkin BEFORE INSERT ON check_ins
        BEGIN
          SELECT RAISE(ABORT, 'simulated failure');
        END
      ''');
      final legacy = FakeLegacyPrefs(legacyRaw(
        habit: _v1Habit(id: 'h1'),
        checkIns: {
          'h1': ['2026-12-21'],
        },
      ));
      final repo = HabitRepository(db, legacy: legacy);

      await expectLater(repo.load(), throwsA(isA<DatabaseException>()));
      await db.db.execute('DROP TRIGGER fail_checkin');

      final dao = HabitDao(db.db);
      expect(await dao.loadHabits(), isEmpty);
      expect(await dao.loadCheckIns(), isEmpty);
      expect(await dao.getMeta(Migrator.migratedKey), isNull);
      expect(legacy.raw, isNotNull);
    });
  });
}
