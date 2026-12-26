import 'dart:convert';
import 'dart:io';

import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/backup_codec.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_utils.dart';

const _v1CreateSql = [
  '''
  CREATE TABLE habits (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    icon_code_point INTEGER NOT NULL,
    color_value INTEGER NOT NULL,
    weekdays TEXT NOT NULL,
    reminder TEXT NOT NULL DEFAULT '',
    note TEXT NOT NULL DEFAULT '',
    archived INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    rev INTEGER NOT NULL DEFAULT 1,
    dirty INTEGER NOT NULL DEFAULT 1,
    deleted_at INTEGER
  )
  ''',
  'CREATE INDEX idx_habits_deleted_at ON habits (deleted_at)',
  '''
  CREATE TABLE check_ins (
    id TEXT PRIMARY KEY,
    habit_id TEXT NOT NULL,
    date TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    rev INTEGER NOT NULL DEFAULT 1,
    dirty INTEGER NOT NULL DEFAULT 1,
    deleted_at INTEGER,
    UNIQUE (habit_id, date)
  )
  ''',
  'CREATE INDEX idx_check_ins_habit_id ON check_ins (habit_id)',
  '''
  CREATE TABLE meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )
  ''',
];

Map<String, Object?> _oldHabitRow({
  String id = 'legacy-habit-1',
  String name = '早起',
  String weekdays = '1,2,3,4,5',
  int archived = 0,
  int rev = 3,
  int dirty = 0,
  int? deletedAt,
}) =>
    {
      'id': id,
      'name': name,
      'icon_code_point': 0xe000,
      'color_value': 0xFF6C8CFF,
      'weekdays': weekdays,
      'reminder': '07:00',
      'note': '旧备注',
      'archived': archived,
      'created_at': 1000,
      'updated_at': 2000,
      'rev': rev,
      'dirty': dirty,
      'deleted_at': deletedAt,
    };

Map<String, Object?> _oldCheckInRow({
  String id = 'c1',
  String habitId = 'legacy-habit-1',
  String date = '2026-12-20',
  int createdAt = 1111,
  int? deletedAt,
}) =>
    {
      'id': id,
      'habit_id': habitId,
      'date': date,
      'created_at': createdAt,
      'updated_at': 2222,
      'rev': 2,
      'dirty': 0,
      'deleted_at': deletedAt,
    };

Future<String> _createV1Database({
  List<Map<String, Object?>> habits = const [],
  List<Map<String, Object?>> checkIns = const [],
  Map<String, String> meta = const {'device_id': 'device-v1'},
  String? extraSql,
}) async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp('daily_habit_v1_');
  final path = p.join(dir.path, 'v1.db');
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, v) async {
        for (final sql in _v1CreateSql) {
          await db.execute(sql);
        }
        for (final h in habits) {
          await db.insert('habits', h);
        }
        for (final c in checkIns) {
          await db.insert('check_ins', c);
        }
        for (final entry in meta.entries) {
          await db.insert('meta', {'key': entry.key, 'value': entry.value});
        }
        if (extraSql != null) await db.execute(extraSql);
      },
    ),
  );
  await db.close();
  return path;
}

Future<Set<String>> _columns(Database db, String table) async {
  final rows = await db.rawQuery('PRAGMA table_info($table)');
  return rows.map((r) => r['name'] as String).toSet();
}

Future<int> _userVersion(Database db) async {
  final rows = await db.rawQuery('PRAGMA user_version');
  return rows.first.values.first as int;
}

Future<Set<String>> _indexes(Database db, String table) async {
  final rows = await db.rawQuery('PRAGMA index_list($table)');
  return rows.map((r) => r['name'] as String).toSet();
}

Future<void> _insertRawCategory(
  Database db,
  String id,
  String name, {
  int? deletedAt,
}) async {
  await db.insert('categories', {
    'id': id,
    'name': name,
    'sort_order': 0,
    'created_at': 1000,
    'updated_at': 1000,
    'rev': 1,
    'dirty': 1,
    'deleted_at': deletedAt,
  });
}

void main() {
  group('新安装 schema v2', () {
    test('建立完整 v2 结构、索引、默认值与 meta', () async {
      final app = await openTestDatabase();
      final db = app.db;
      expect(await _userVersion(db), 4);

      expect(
        await _columns(db, 'habits'),
        containsAll([
          'category_id',
          'schedule_type',
          'interval_days',
          'start_date',
          'end_date',
          'precheck_enabled',
          'precheck_content',
          'post_note_enabled',
          'encouragement_enabled',
          'encouragement_text',
        ]),
      );
      expect(await _columns(db, 'check_ins'),
          containsAll(['note', 'completed_at']));
      expect(
        await _columns(db, 'categories'),
        {
          'id',
          'name',
          'sort_order',
          'created_at',
          'updated_at',
          'rev',
          'dirty',
          'deleted_at',
        },
      );
      expect(
        await _indexes(db, 'categories'),
        containsAll([
          'idx_categories_deleted_at',
          'idx_categories_active_name',
        ]),
      );

      // 部分唯一索引：有效分类名称大小写不敏感唯一
      await _insertRawCategory(db, 'c1', 'Study');
      await expectLater(
        _insertRawCategory(db, 'c2', 'study'),
        throwsA(isA<DatabaseException>()),
      );
      // 软删除后允许重建同名分类
      await db.update('categories', {'deleted_at': 1234},
          where: 'id = ?', whereArgs: ['c1']);
      await _insertRawCategory(db, 'c2', 'study');

      // 确认索引使用 NOCASE 排序规则
      final xinfo = await db.rawQuery('PRAGMA index_xinfo(idx_categories_active_name)');
      expect(
        xinfo.any((r) => r['name'] == 'name' && r['coll'] == 'NOCASE'),
        true,
      );

      final dao = HabitDao(db);
      expect(await dao.getMeta('schema_version'), '4');
      expect(await dao.getMeta('sound_enabled'), '1');
      expect(await dao.getSoundEnabled(), true);
      await app.close();
    });
  });

  group('v1 → v2 升级', () {
    test('保留旧数据并补齐新列默认值与 completed_at 回填', () async {
      final path = await _createV1Database(
        habits: [
          _oldHabitRow(),
          _oldHabitRow(
            id: 'deleted-habit',
            name: '已删',
            weekdays: '6,7',
            archived: 1,
            rev: 5,
            dirty: 1,
            deletedAt: 1500,
          ),
        ],
        checkIns: [
          _oldCheckInRow(),
          _oldCheckInRow(
            id: 'c2',
            habitId: 'deleted-habit',
            date: '2026-12-19',
            createdAt: 3333,
            deletedAt: 4444,
          ),
        ],
      );

      final app = await AppDatabase.openAt(path, factory: databaseFactoryFfi);
      final db = app.db;
      expect(await _userVersion(db), 4);

      final dao = HabitDao(db);
      final habits = await dao.loadHabits();
      expect(habits.length, 2);
      final old = habits.firstWhere((h) => h.id == 'legacy-habit-1');
      expect(old.name, '早起');
      expect(old.iconCodePoint, 0xe000);
      expect(old.colorValue, 0xFF6C8CFF);
      expect(old.weekdays, [1, 2, 3, 4, 5]);
      expect(old.reminder, '07:00');
      expect(old.note, '旧备注');
      expect(old.archived, false);
      expect(old.createdAtMs, 1000);
      expect(old.updatedAtMs, 2000);
      expect(old.rev, 3);
      expect(old.dirty, false);
      expect(old.deletedAtMs, isNull);
      expect(old.categoryId, isNull);
      expect(old.scheduleType, 'weekdays');
      expect(old.intervalDays, isNull);
      expect(old.startDate, isNull);
      expect(old.endDate, isNull);
      expect(old.precheckEnabled, false);
      expect(old.precheckContent, '');
      expect(old.postNoteEnabled, false);
      expect(old.encouragementEnabled, false);
      expect(old.encouragementText, '');

      final deleted = habits.firstWhere((h) => h.id == 'deleted-habit');
      expect(deleted.deletedAtMs, 1500);
      expect(deleted.archived, true);
      expect(deleted.weekdays, [6, 7]);
      expect(deleted.rev, 5);
      expect(deleted.dirty, true);

      final checkIns = await dao.loadCheckIns();
      expect(checkIns.length, 2);
      final c1 = checkIns.firstWhere((c) => c.id == 'c1');
      expect(c1.createdAtMs, 1111);
      expect(c1.completedAtMs, 1111);
      expect(c1.note, '');
      expect(c1.rev, 2);
      expect(c1.dirty, false);
      final c2 = checkIns.firstWhere((c) => c.id == 'c2');
      expect(c2.createdAtMs, 3333);
      expect(c2.completedAtMs, 3333);
      expect(c2.deletedAtMs, 4444);

      // 结构、索引与 meta
      expect(await _columns(db, 'habits'), contains('category_id'));
      expect(await _columns(db, 'check_ins'),
          containsAll(['note', 'completed_at']));
      expect(
        await _indexes(db, 'categories'),
        containsAll([
          'idx_categories_deleted_at',
          'idx_categories_active_name',
        ]),
      );
      expect(await dao.getMeta('schema_version'), '4');
      expect(await dao.getMeta('sound_enabled'), '1');
      expect(await dao.getMeta('device_id'), 'device-v1');

      // v3 已移除 (habit_id, date) 唯一约束，允许同一天多条记录。

      // 再次打开不重复迁移、数据不变
      await app.close();
      final reopened =
          await AppDatabase.openAt(path, factory: databaseFactoryFfi);
      expect(await _userVersion(reopened.db), 4);
      final dao2 = HabitDao(reopened.db);
      expect((await dao2.loadHabits()).length, 2);
      expect((await dao2.loadCheckIns()).length, 2);
      await reopened.close();
    });

    test('已有 sound_enabled 值不被升级覆盖', () async {
      final path = await _createV1Database(
        meta: const {'device_id': 'd1', 'sound_enabled': '1'},
      );
      final app = await AppDatabase.openAt(path, factory: databaseFactoryFfi);
      final dao = HabitDao(app.db);
      expect(await dao.getMeta('sound_enabled'), '1');
      expect(await dao.getSoundEnabled(), true);
      expect(await dao.getMeta('schema_version'), '4');
      await app.close();
    });
  });

  group('D-11 迁移失败回滚', () {
    const v1HabitColumns = {
      'id',
      'name',
      'icon_code_point',
      'color_value',
      'weekdays',
      'reminder',
      'note',
      'archived',
      'created_at',
      'updated_at',
      'rev',
      'dirty',
      'deleted_at',
    };
    const v1CheckInColumns = {
      'id',
      'habit_id',
      'date',
      'created_at',
      'updated_at',
      'rev',
      'dirty',
      'deleted_at',
    };

    test('预置缺少列的同名 categories 表导致索引创建失败并完整回滚', () async {
      final path = await _createV1Database(
        habits: [_oldHabitRow()],
        checkIns: [_oldCheckInRow()],
        extraSql: 'CREATE TABLE categories (id TEXT PRIMARY KEY)',
      );

      // 夹具本身是合法可打开的 v1 库，故障只会发生在迁移过程。
      final fixture = await databaseFactoryFfi.openDatabase(path);
      expect(await _userVersion(fixture), 1);
      expect(await _columns(fixture, 'habits'), v1HabitColumns);
      expect(await _columns(fixture, 'check_ins'), v1CheckInColumns);
      expect(await _columns(fixture, 'categories'), {'id'});
      expect(
        (await _indexes(fixture, 'categories'))
            .where((name) => name.startsWith('idx_categories_')),
        isEmpty,
      );
      expect((await fixture.query('habits')).length, 1);
      expect((await fixture.query('check_ins')).length, 1);
      expect((await fixture.query('meta')).map((r) => r['key']), ['device_id']);
      await fixture.close();

      // 失败点必须是迁移中的业务索引创建（CREATE INDEX ... deleted_at）。
      await expectLater(
        AppDatabase.openAt(path, factory: databaseFactoryFfi),
        throwsA(
          isA<DatabaseException>().having(
            (e) => e.toString(),
            'message',
            contains('idx_categories_deleted_at'),
          ),
        ),
      );

      final raw = await databaseFactoryFfi.openDatabase(path);
      expect(await _userVersion(raw), 1);
      // 冲突夹具保持原样；业务索引均未建立（忽略 sqlite_autoindex_categories_1）。
      expect(await _columns(raw, 'categories'), {'id'});
      expect(
        (await _indexes(raw, 'categories'))
            .where((name) => name.startsWith('idx_categories_')),
        isEmpty,
      );
      // 没有半成品 v2 结构：旧表列集合与 v1 完全一致
      expect(await _columns(raw, 'habits'), v1HabitColumns);
      expect(await _columns(raw, 'check_ins'), v1CheckInColumns);
      // 没有迁移标记或默认设置写入
      final oldMeta = await raw.query('meta');
      expect(oldMeta.map((r) => r['key']), ['device_id']);
      expect(oldMeta.single['value'], 'device-v1');
      expect(await raw.query('meta',
          where: 'key = ?', whereArgs: ['schema_version']), isEmpty);
      expect(await raw.query('meta',
          where: 'key = ?', whereArgs: ['sound_enabled']), isEmpty);
      // 旧数据完整（逐字段核对）
      final oldHabits = await raw.query('habits');
      expect(oldHabits.length, 1);
      expect(oldHabits.single['id'], 'legacy-habit-1');
      expect(oldHabits.single['name'], '早起');
      expect(oldHabits.single['weekdays'], '1,2,3,4,5');
      expect(oldHabits.single['reminder'], '07:00');
      expect(oldHabits.single['created_at'], 1000);
      expect(oldHabits.single['updated_at'], 2000);
      expect(oldHabits.single['rev'], 3);
      expect(oldHabits.single['dirty'], 0);
      final oldCheckIns = await raw.query('check_ins');
      expect(oldCheckIns.length, 1);
      expect(oldCheckIns.single['id'], 'c1');
      expect(oldCheckIns.single['habit_id'], 'legacy-habit-1');
      expect(oldCheckIns.single['date'], '2026-12-20');
      expect(oldCheckIns.single['created_at'], 1111);
      expect(oldCheckIns.single['updated_at'], 2222);
      expect(oldCheckIns.single['rev'], 2);

      // 移除夹具后重试成功
      await raw.execute('DROP TABLE categories');
      await raw.close();
      final app = await AppDatabase.openAt(path, factory: databaseFactoryFfi);
      expect(await _userVersion(app.db), 4);
      final dao = HabitDao(app.db);
      expect((await dao.loadHabits()).length, 1);
      expect((await dao.loadCheckIns()).length, 1);
      expect((await dao.loadCheckIns()).single.completedAtMs, 1111);
      expect(await dao.getMeta('schema_version'), '4');
      expect(await dao.getMeta('sound_enabled'), '1');
      await app.close();
    });
  });

  group('schema v2 下的旧 SharedPreferences 迁移', () {
    test('旧数据新列取默认值，迁移与备份兼容', () async {
      final legacyRaw = jsonEncode({
        'version': 1,
        'data': {
          'habits': [
            {
              'id': 'prefs-1',
              'name': '阅读',
              'weekdays': [1, 3, 5],
              'createdAtMs': 3000,
              'updatedAtMs': 4000,
            },
          ],
          'checkIns': {
            'prefs-1': ['2026-12-21'],
          },
        },
      });
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(legacyRaw));
      await repo.load();
      final dao = HabitDao(db.db);
      final habits = await dao.loadHabits();
      expect(habits.length, 1);
      expect(habits.single.scheduleType, 'weekdays');
      expect(habits.single.categoryId, isNull);
      expect(habits.single.precheckEnabled, false);
      expect(habits.single.postNoteEnabled, false);
      final checkIns = await dao.loadCheckIns();
      expect(checkIns.single.note, '');
      expect(checkIns.single.effectiveCompletedAtMs,
          checkIns.single.createdAtMs);
      expect(await dao.getMeta('schema_version'), '4');
      expect(repo.soundEnabled, true);
      await repo.flush();
    });
  });

  group('分类数据层', () {
    Future<({HabitRepository repo, HabitDao dao})> seeded() async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      return (repo: repo, dao: HabitDao(db.db));
    }

    test('名称 trim、长度校验、大小写不敏感唯一与软删除后重建', () async {
      final s = await seeded();
      final cat = await s.repo.addCategory(' 健康 ');
      expect(cat.name, '健康');
      final study = await s.repo.addCategory('Study');
      expect(study.name, 'Study');

      await expectLater(
        s.repo.addCategory('study'),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        s.repo.addCategory('   '),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        s.repo.addCategory('a' * 21),
        throwsA(isA<FormatException>()),
      );
      expect(s.repo.activeCategories.length, 2);

      await s.repo.deleteCategory(study.id);
      expect(s.repo.activeCategories.length, 1);
      expect(
        s.repo.allCategories.where((c) => c.deleted).single.id,
        study.id,
      );
      // 软删除后允许同名重建
      final rebuilt = await s.repo.addCategory('STUDY');
      expect(rebuilt.id, isNot(study.id));
      expect(s.repo.activeCategories.length, 2);
    });

    test('删除分类单事务清空引用，失败回滚（D-08）', () async {
      final s = await seeded();
      final cat = await s.repo.addCategory('健康');
      final habit = await s.repo.addHabit(
        name: '喝水',
        icon: Icons.water_drop,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        categoryId: cat.id,
      );
      expect(habit.categoryId, cat.id);
      final beforeHabit = (await s.dao.findHabit(habit.id))!;
      final beforeCategory = (await s.dao.findCategory(cat.id))!;

      // 触发器使 habits 更新失败：删除分类整体回滚
      await s.dao.db.execute('''
        CREATE TRIGGER fail_habit_update BEFORE UPDATE ON habits
        BEGIN
          SELECT RAISE(ABORT, 'simulated failure');
        END
      ''');
      await expectLater(
        s.repo.deleteCategory(cat.id),
        throwsA(isA<DatabaseException>()),
      );
      final afterFailHabit = (await s.dao.findHabit(habit.id))!;
      final afterFailCategory = (await s.dao.findCategory(cat.id))!;
      expect(afterFailHabit.categoryId, cat.id);
      expect(afterFailHabit.rev, beforeHabit.rev);
      expect(afterFailCategory.deletedAtMs, isNull);
      expect(afterFailCategory.rev, beforeCategory.rev);
      expect(s.repo.activeCategories.single.id, cat.id);
      expect(s.repo.activeHabits.single.categoryId, cat.id);

      await s.dao.db.execute('DROP TRIGGER fail_habit_update');
      await s.repo.deleteCategory(cat.id);
      final clearedHabit = (await s.dao.findHabit(habit.id))!;
      expect(clearedHabit.categoryId, isNull);
      expect(clearedHabit.rev, beforeHabit.rev + 1);
      expect(clearedHabit.dirty, true);
      final deletedCategory = (await s.dao.findCategory(cat.id))!;
      expect(deletedCategory.deletedAtMs, isNotNull);
      expect(deletedCategory.rev, beforeCategory.rev + 1);
      expect(s.repo.activeHabits.single.categoryId, isNull);
      expect(s.repo.activeCategories, isEmpty);
    });
  });

  group('本机 sound_enabled 设置', () {
    test('默认开启，可关闭并在重新加载后保持', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      expect(repo.soundEnabled, true);
      await repo.setSoundEnabled(false);
      expect(await HabitDao(db.db).getMeta('sound_enabled'), '0');

      final reloaded = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await reloaded.load();
      expect(reloaded.soundEnabled, false);
    });

    test('缺失 sound_enabled 时读取按开启处理', () async {
      final db = await openTestDatabase();
      await db.db.delete('meta',
          where: 'key = ?', whereArgs: ['sound_enabled']);
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      expect(repo.soundEnabled, true);
      // 缺失键导出仍为 v3
      final raw = await repo.exportBackup();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['version'], BackupCodec.currentVersion);
    });

    test('旧默认关闭的开发数据库首次加载改为开启，用户关闭后重启仍关闭', () async {
      final db = await openTestDatabase();
      await db.db.insert(
        'meta',
        {'key': 'sound_enabled', 'value': '0'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await db.db.delete(
        'meta',
        where: 'key = ?',
        whereArgs: ['sound_enabled_default_initialized'],
      );

      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      expect(repo.soundEnabled, isTrue);
      expect(
        await HabitDao(db.db).getMeta('sound_enabled_default_initialized'),
        '1',
      );

      await repo.setSoundEnabled(false);
      expect(await HabitDao(db.db).getMeta('sound_enabled'), '0');

      final reloaded = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await reloaded.load();
      expect(reloaded.soundEnabled, isFalse);
    });
  });

  group('check_ins 底层写库语义', () {
    test('首次打卡、幂等、撤销保留备注与时间、再次打卡复用行', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);

      final first = await repo.checkIn(habit, day);
      expect(first.alreadyChecked, false);
      expect(first.revived, false);
      expect(first.checkIn.rev, 1);
      expect(first.checkIn.completedAtMs, first.checkIn.createdAtMs);
      final originalCreatedAt = first.checkIn.createdAtMs;
      final originalId = first.checkIn.id;

      final again = await repo.checkIn(habit, day);
      expect(again.alreadyChecked, true);
      expect(again.checkIn.rev, 1);
      expect(again.checkIn.id, originalId);

      final noted =
          await repo.updateCheckInNote(habit, day, '保留我');
      expect(noted!.note, '保留我');
      expect(noted.completedAtMs, first.checkIn.completedAtMs);
      expect(noted.createdAtMs, originalCreatedAt);
      expect(noted.rev, 2);

      await repo.undoCheckIn(habit, day);
      final dao = HabitDao(db.db);
      var row = (await dao.findCheckIn(habit.id, '2026-12-21'))!;
      expect(row.deleted, true);
      expect(row.note, '保留我');
      expect(row.createdAtMs, originalCreatedAt);

      final revived = await repo.checkIn(habit, day);
      expect(revived.revived, true);
      expect(revived.alreadyChecked, false);
      expect(revived.checkIn.id, originalId);
      expect(revived.checkIn.createdAtMs, originalCreatedAt);
      expect(revived.checkIn.note, '保留我');
      expect(revived.checkIn.deleted, false);
      expect(revived.checkIn.completedAtMs,
          greaterThanOrEqualTo(first.checkIn.completedAtMs));
      row = (await dao.findCheckIn(habit.id, '2026-12-21'))!;
      expect(row.rev, 4);
      expect(await dao.loadCheckIns(), hasLength(1));
    });

    test('Habit.validateForSave 拒绝非法周期与开关组合', () {
      final base = Habit(
        id: 'h1',
        name: '习惯',
        iconCodePoint: 0,
        colorValue: 0,
        weekdays: [1],
        createdAtMs: 1,
        updatedAtMs: 1,
      );
      expect(base.validateForSave(), isNull);
      expect(
        base
            .copyWith(
              scheduleType: 'interval',
              intervalDays: 1,
              startDate: '2026-12-21',
            )
            .validateForSave(),
        isNotNull,
      );
      expect(
        base
            .copyWith(
              scheduleType: 'interval',
              intervalDays: 2,
            )
            .validateForSave(),
        isNotNull,
      );
      expect(
        base
            .copyWith(
              scheduleType: 'interval',
              intervalDays: 2,
              startDate: '2026-12-21',
              endDate: '2026-12-20',
            )
            .validateForSave(),
        isNotNull,
      );
      expect(
        base.copyWith(precheckEnabled: true, precheckContent: '  ').validateForSave(),
        isNotNull,
      );
      expect(
        base
            .copyWith(encouragementEnabled: true, encouragementText: 'x' * 61)
            .validateForSave(),
        isNotNull,
      );
      expect(base.copyWith(intervalDays: 2).validateForSave(), isNotNull);
    });
  });
}
