import 'dart:io';

import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_utils.dart';

const _v2CreateSql = [
  '''CREATE TABLE habits (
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
    deleted_at INTEGER,
    category_id TEXT,
    schedule_type TEXT NOT NULL DEFAULT 'weekdays',
    interval_days INTEGER,
    start_date TEXT,
    end_date TEXT,
    precheck_enabled INTEGER NOT NULL DEFAULT 0,
    precheck_content TEXT NOT NULL DEFAULT '',
    post_note_enabled INTEGER NOT NULL DEFAULT 0,
    encouragement_enabled INTEGER NOT NULL DEFAULT 0,
    encouragement_text TEXT NOT NULL DEFAULT ''
  )''',
  'CREATE INDEX idx_habits_deleted_at ON habits (deleted_at)',
  '''CREATE TABLE categories (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    sort_order INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    rev INTEGER NOT NULL DEFAULT 1,
    dirty INTEGER NOT NULL DEFAULT 1,
    deleted_at INTEGER
  )''',
  'CREATE INDEX idx_categories_deleted_at ON categories (deleted_at)',
  '''CREATE UNIQUE INDEX idx_categories_active_name
    ON categories (name COLLATE NOCASE) WHERE deleted_at IS NULL''',
  '''CREATE TABLE check_ins (
    id TEXT PRIMARY KEY,
    habit_id TEXT NOT NULL,
    date TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    rev INTEGER NOT NULL DEFAULT 1,
    dirty INTEGER NOT NULL DEFAULT 1,
    deleted_at INTEGER,
    note TEXT NOT NULL DEFAULT '',
    completed_at INTEGER NOT NULL DEFAULT 0,
    UNIQUE (habit_id, date)
  )''',
  'CREATE INDEX idx_check_ins_habit_id ON check_ins (habit_id)',
  'CREATE INDEX idx_check_ins_habit_date ON check_ins (habit_id, date)',
  '''CREATE TABLE meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )''',
];

Future<String> _createV2Database({
  List<Map<String, Object?>> habits = const [],
  List<Map<String, Object?>> checkIns = const [],
  Map<String, String> meta = const {'device_id': 'device-v2'},
}) async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp('daily_habit_v2_');
  final path = p.join(dir.path, 'v2.db');
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 2,
      onCreate: (db, v) async {
        for (final sql in _v2CreateSql) {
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
      },
    ),
  );
  await db.close();
  return path;
}

Map<String, Object?> _v2Habit({
  String id = 'h1',
  String name = '习惯',
  String reminder = '07:30',
  String note = '旧备注',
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
      'weekdays': '1,2,3,4,5',
      'reminder': reminder,
      'note': note,
      'archived': archived,
      'created_at': 1000,
      'updated_at': 2000,
      'rev': rev,
      'dirty': dirty,
      'deleted_at': deletedAt,
      'category_id': null,
      'schedule_type': 'weekdays',
      'interval_days': null,
      'start_date': null,
      'end_date': null,
      'precheck_enabled': 0,
      'precheck_content': '',
      'post_note_enabled': 0,
      'encouragement_enabled': 0,
      'encouragement_text': '',
    };

Map<String, Object?> _v2CheckIn({
  String id = 'c1',
  String habitId = 'h1',
  String date = '2026-12-20',
  String note = '日志',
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
      'note': note,
      'completed_at': createdAt,
    };

void main() {
  group('UX2 v2 -> v3 migration', () {
    test('真实 v2 fixture 迁移后 schema 为 v3 且数据完整保留', () async {
      final path = await _createV2Database(
        habits: [_v2Habit(), _v2Habit(id: 'h2', name: '已删', archived: 1, deletedAt: 1500, reminder: '')],
        checkIns: [
          _v2CheckIn(),
          _v2CheckIn(id: 'c2', habitId: 'h2', date: '2026-12-19', deletedAt: 4444, note: '撤销日志'),
        ],
        meta: const {'device_id': 'device-v2', 'sound_enabled': '0'},
      );

      final app = await AppDatabase.openAt(path, factory: databaseFactoryFfi);
      final db = app.db;
      expect(await _userVersion(db), 4);

      final dao = HabitDao(db);
      final habits = await dao.loadHabits();
      expect(habits.length, 2);
      final h1 = habits.firstWhere((h) => h.id == 'h1');
      expect(h1.name, '习惯');
      expect(h1.note, '旧备注');
      expect(h1.reminder, '07:30');
      expect(h1.rev, 3);
      expect(h1.dirty, false);
      expect(h1.deletedAtMs, isNull);
      expect(h1.dailyTargetCount, 1);
      expect(h1.reminderTimes, '[{"time":"07:30","repeatCount":1}]');
      final h2 = habits.firstWhere((h) => h.id == 'h2');
      expect(h2.deletedAtMs, 1500);
      expect(h2.archived, true);
      expect(h2.reminder, '');
      expect(h2.reminderTimes, '[]');

      final checkIns = await dao.loadCheckIns();
      expect(checkIns.length, 2);
      final c1 = checkIns.firstWhere((c) => c.id == 'c1');
      expect(c1.note, '日志');
      expect(c1.completedAtMs, 1111);
      expect(c1.rev, 2);
      expect(c1.dirty, false);
      expect(c1.quantity, 1);
      final c2 = checkIns.firstWhere((c) => c.id == 'c2');
      expect(c2.deletedAtMs, 4444);
      expect(c2.note, '撤销日志');

      expect(await dao.getMeta('schema_version'), '4');
      expect(await dao.getMeta('device_id'), 'device-v2');
      expect(await dao.getMeta('sound_enabled'), '0');

      // 目标历史初始记录
      final histories = await dao.loadTargetHistory();
      expect(histories.length, 2);
      for (final h in histories) {
        expect(h.dailyTargetCount, 1);
        expect(h.effectiveDate, '1970-01-01');
      }

      // 索引
      expect(await _indexes(db, 'check_ins'), contains('idx_check_ins_habit_date'));
      expect(await _indexes(db, 'habit_target_history'), contains('idx_target_history_habit_date_unique'));
      // 原 v2 的 UNIQUE (habit_id,date) 已移除：idx_check_ins_habit_date 为非唯一索引。
      final checkInsIndexList = await db.rawQuery('PRAGMA index_list(check_ins)');
      final habitDateIdx = checkInsIndexList.firstWhere((r) => r['name'] == 'idx_check_ins_habit_date');
      expect(habitDateIdx['unique'], 0);

      await app.close();
    });

    test('v2 -> v3 迁移后同一 habit/date 可插入两条有效打卡', () async {
      final path = await _createV2Database(
        habits: [_v2Habit()],
        checkIns: [_v2CheckIn()],
      );
      final app = await AppDatabase.openAt(path, factory: databaseFactoryFfi);
      final dao = HabitDao(app.db);
      final second = CheckIn(
        id: 'c2',
        habitId: 'h1',
        dateKey: '2026-12-20',
        createdAtMs: 2222,
        completedAtMs: 2222,
        updatedAtMs: 2222,
        quantity: 1,
      );
      await dao.insertCheckIn(second);
      final rows = await dao.findCheckInsByHabitDate('h1', '2026-12-20');
      expect(rows.length, 2);
      await app.close();
    });

    test('重复 (habit_id,effective_date) 被数据库唯一索引拒绝', () async {
      final db = await openTestDatabase();
      final dao = HabitDao(db.db);
      await dao.upsertTargetHistory(HabitTargetHistory(
        habitId: 'h1',
        dailyTargetCount: 2,
        effectiveDate: '2026-12-20',
        createdAtMs: 1000,
      ));
      await expectLater(
        db.db.insert('habit_target_history', {
          'habit_id': 'h1',
          'daily_target_count': 3,
          'effective_date': '2026-12-20',
          'created_at': 2000,
        }),
        throwsA(isA<DatabaseException>()),
      );
      await db.close();
    });

    test('PRAGMA foreign_keys 开启', () async {
      final db = await openTestDatabase();
      final rows = await db.db.rawQuery('PRAGMA foreign_keys');
      expect(rows.first.values.first, 1);
      await db.close();
    });

    test('原有必要索引保留', () async {
      final db = await openTestDatabase();
      final habitsIdx = await _indexes(db.db, 'habits');
      expect(habitsIdx, contains('idx_habits_deleted_at'));
      final checkInsIdx = await _indexes(db.db, 'check_ins');
      expect(checkInsIdx, containsAll(['idx_check_ins_habit_id', 'idx_check_ins_habit_date']));
      final catIdx = await _indexes(db.db, 'categories');
      expect(catIdx, containsAll(['idx_categories_deleted_at', 'idx_categories_active_name']));
      await db.close();
    });
  });
}

Future<Set<String>> _indexes(Database db, String table) async {
  final rows = await db.rawQuery('PRAGMA index_list($table)');
  return rows.map((r) => r['name'] as String).toSet();
}

Future<int> _userVersion(Database db) async {
  final rows = await db.rawQuery('PRAGMA user_version');
  return rows.first.values.first as int;
}
