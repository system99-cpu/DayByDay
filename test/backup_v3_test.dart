import 'dart:convert';

import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/db/backup_codec.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show Database, DatabaseException;

import 'test_utils.dart';

Map<String, dynamic> _habit({
  String id = 'h1',
  String name = '习惯',
  List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
  String? categoryId,
  String scheduleType = 'weekdays',
  Object? intervalDays,
  Object? startDate,
  Object? endDate,
  Object? precheckEnabled = false,
  Object? precheckContent = '',
  Object? postNoteEnabled = false,
  Object? encouragementEnabled = false,
  Object? encouragementText = '',
  bool archived = false,
  int? deletedAt,
  int createdAtMs = 1000,
  int updatedAtMs = 2000,
  int rev = 1,
  bool dirty = true,
}) =>
    {
      'id': id,
      'name': name,
      'iconCodePoint': 0xe000,
      'colorValue': 0xFF6C8CFF,
      'weekdays': weekdays,
      'reminder': '',
      'note': '',
      'createdAtMs': createdAtMs,
      'updatedAtMs': updatedAtMs,
      'archived': archived,
      'rev': rev,
      'dirty': dirty,
      'deletedAt': deletedAt,
      'categoryId': categoryId,
      'scheduleType': scheduleType,
      'intervalDays': intervalDays,
      'startDate': startDate,
      'endDate': endDate,
      'precheckEnabled': precheckEnabled,
      'precheckContent': precheckContent,
      'postNoteEnabled': postNoteEnabled,
      'encouragementEnabled': encouragementEnabled,
      'encouragementText': encouragementText,
    };

Map<String, dynamic> _checkIn({
  String id = 'c1',
  String habitId = 'h1',
  String date = '2026-12-21',
  Object? createdAtMs = 1000,
  Object? completedAtMs = 2000,
  Object? note = '',
  int? deletedAt,
  int updatedAtMs = 2000,
  int rev = 1,
  bool dirty = true,
}) =>
    {
      'id': id,
      'habitId': habitId,
      'date': date,
      'createdAtMs': createdAtMs,
      'completedAtMs': completedAtMs,
      'updatedAtMs': updatedAtMs,
      'rev': rev,
      'dirty': dirty,
      'deletedAt': deletedAt,
      'note': note,
    };

Map<String, dynamic> _category({
  String id = 'cat-1',
  String name = '健康',
  Object? sortOrder = 0,
  Object? createdAtMs = 1000,
  Object? updatedAtMs = 2000,
  Object? rev = 1,
  Object? dirty = true,
  int? deletedAt,
}) =>
    {
      'id': id,
      'name': name,
      'sortOrder': sortOrder,
      'createdAtMs': createdAtMs,
      'updatedAtMs': updatedAtMs,
      'rev': rev,
      'dirty': dirty,
      'deletedAt': deletedAt,
    };

String _raw({
  List<Map<String, dynamic>>? habits,
  List<Map<String, dynamic>>? checkIns,
  List<Map<String, dynamic>>? categories,
  int? version = 3,
  Map<String, dynamic>? meta,
  bool includeHabits = true,
  bool includeCheckIns = true,
  bool includeCategories = true,
}) =>
    jsonEncode({
      'version': ?version,
      'data': {
        if (includeHabits) 'habits': habits ?? <Map<String, dynamic>>[],
        if (includeCheckIns) 'checkIns': checkIns ?? <Map<String, dynamic>>[],
        if (includeCategories)
          'categories': categories ?? <Map<String, dynamic>>[],
        'meta': meta ?? {'deviceId': 'dev'},
      },
    });

String _baseValid({
  List<Map<String, dynamic>>? habits,
  List<Map<String, dynamic>>? checkIns,
  List<Map<String, dynamic>>? categories,
  Map<String, dynamic>? meta,
}) =>
    _raw(
      habits: habits ?? [_habit(categoryId: 'cat-1')],
      checkIns: checkIns ?? [_checkIn()],
      categories: categories ?? [_category()],
      meta: meta,
    );

Future<Map<String, List<Map<String, Object?>>>> _snapshot(Database db) async =>
    {
      'habits': await db.query('habits', orderBy: 'id'),
      'check_ins': await db.query('check_ins', orderBy: 'id'),
      'categories': await db.query('categories', orderBy: 'id'),
    };

Future<({HabitRepository repo, HabitDao dao, AppDatabase db, String habitId})>
    _seededRepo() async {
  final db = await openTestDatabase();
  final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
  await repo.load();
  final cat = await repo.addCategory('健康');
  final habit = await repo.addHabit(
    name: '原有习惯',
    icon: Icons.flag,
    color: Colors.blue,
    weekdays: [1, 2, 3, 4, 5, 6, 7],
    categoryId: cat.id,
  );
  await repo.checkIn(habit, DateTime(2026, 12, 21));
  await repo.flush();
  return (
    repo: repo,
    dao: HabitDao(db.db),
    db: db,
    habitId: habit.id,
  );
}

void main() {
  group('v3 导出', () {
    test('结构完整，字段含新列、note、completedAtMs、categories，meta 仅 deviceId',
        () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final cat = await repo.addCategory('健康');
      final habit = await repo.addHabit(
        name: '早起',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 3, 5],
        categoryId: cat.id,
        scheduleType: 'interval',
        intervalDays: 2,
        startDate: '2026-12-21',
        endDate: '2027-01-31',
        precheckEnabled: true,
        precheckContent: '先喝水',
        postNoteEnabled: true,
        encouragementEnabled: true,
        encouragementText: '每天一小步',
      );
      await repo.checkIn(habit, DateTime(2026, 12, 21));
      await repo.updateCheckInNote(habit, DateTime(2026, 12, 21), '今天不错');
      await repo.setSoundEnabled(true);
      await repo.flush();

      final exported = await repo.exportBackup();
      final decoded = jsonDecode(exported) as Map<String, dynamic>;
      expect(decoded['version'], 4);
      final data = decoded['data'] as Map<String, dynamic>;
      expect(data.keys, containsAll(['habits', 'checkIns', 'categories', 'meta']));
      expect((data['meta'] as Map).keys, ['deviceId']);
      expect(exported.contains('sound_enabled'), false);

      final h = (data['habits'] as List).single as Map<String, dynamic>;
      expect(h['categoryId'], cat.id);
      expect(h['scheduleType'], 'interval');
      expect(h['intervalDays'], 2);
      expect(h['startDate'], '2026-12-21');
      expect(h['endDate'], '2027-01-31');
      expect(h['weekdays'], [1, 3, 5]);
      expect(h['precheckEnabled'], true);
      expect(h['precheckContent'], '先喝水');
      expect(h['postNoteEnabled'], true);
      expect(h['encouragementEnabled'], true);
      expect(h['encouragementText'], '每天一小步');

      final c = (data['checkIns'] as List).single as Map<String, dynamic>;
      expect(c['note'], '今天不错');
      expect(c['completedAtMs'], greaterThan(0));
      expect(c['createdAtMs'], greaterThan(0));

      final categories = data['categories'] as List;
      expect(categories.length, 1);
      expect(
        (categories.single as Map).keys,
        containsAll([
          'id',
          'name',
          'sortOrder',
          'createdAtMs',
          'updatedAtMs',
          'rev',
          'dirty',
          'deletedAt',
        ]),
      );
      await repo.flush();
    });
  });

  group('v1 / v2 导入默认值', () {
    test('v2 导入：新字段默认、note 空、completed_at=created_at', () async {
      final db = await openTestDatabase();
      final r = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await r.load();
      final d = HabitDao(db.db);
      final v2 = jsonEncode({
        'version': 2,
        'data': {
          'habits': [
            {
              'id': 'old-h',
              'name': '旧习惯',
              'iconCodePoint': 0xe000,
              'colorValue': 0xFF6C8CFF,
              'weekdays': [1, 2],
              'reminder': '07:00',
              'note': '旧备注',
              'createdAtMs': 1000,
              'updatedAtMs': 2000,
              'archived': true,
              'rev': 2,
              'dirty': false,
              'deletedAt': null,
            },
          ],
          'checkIns': [
            {
              'id': 'old-c',
              'habitId': 'old-h',
              'date': '2026-12-21',
              'createdAtMs': 1234,
              'updatedAtMs': 2345,
              'rev': 1,
              'dirty': false,
              'deletedAt': null,
            },
          ],
          'meta': {'deviceId': 'old-device'},
        },
      });
      await r.restoreFromBackup(v2);
      final habits = await d.loadHabits();
      final h = habits.single;
      expect(h.categoryId, isNull);
      expect(h.scheduleType, 'weekdays');
      expect(h.intervalDays, isNull);
      expect(h.startDate, isNull);
      expect(h.endDate, isNull);
      expect(h.precheckEnabled, false);
      expect(h.precheckContent, '');
      expect(h.postNoteEnabled, false);
      expect(h.encouragementEnabled, false);
      expect(h.encouragementText, '');
      expect(h.archived, true);
      expect(h.dirty, true);
      final c = (await d.loadCheckIns()).single;
      expect(c.note, '');
      expect(c.createdAtMs, 1234);
      expect(c.completedAtMs, 1234);
      expect(c.dirty, true);
      expect(await d.loadCategories(), isEmpty);
    });

    test('v1 导入：新字段默认、note 空、completed_at=created_at', () async {
      final db = await openTestDatabase();
      final r = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await r.load();
      final d = HabitDao(db.db);
      final v1 = jsonEncode({
        'version': 1,
        'data': {
          'habits': [
            {
              'id': 'h1',
              'name': '旧习惯',
              'weekdays': [1, 2, 3],
              'createdAtMs': 1000,
              'updatedAtMs': 1000,
            },
          ],
          'checkIns': {
            'h1': ['2026-12-21'],
          },
        },
      });
      await r.restoreFromBackup(v1);
      final h = (await d.loadHabits()).single;
      expect(h.scheduleType, 'weekdays');
      expect(h.categoryId, isNull);
      expect(h.precheckEnabled, false);
      expect(h.encouragementText, '');
      final c = (await d.loadCheckIns()).single;
      expect(c.note, '');
      expect(c.completedAtMs, c.createdAtMs);
      expect(c.completedAtMs, greaterThan(0));
    });
  });

  group('v3 往返与关联', () {
    test('分类（含 tombstone）、习惯字段、日志、完成时间、tombstone 完整恢复；本机 meta 保留',
        () async {
      final source = await openTestDatabase();
      final repoA = HabitRepository(source, legacy: FakeLegacyPrefs(null));
      await repoA.load();
      final active = await repoA.addCategory('健康');
      final removed = await repoA.addCategory('学习');
      await repoA.deleteCategory(removed.id);
      final habit = await repoA.addHabit(
        name: '跑步',
        icon: Icons.directions_run,
        color: Colors.green,
        weekdays: [1, 3, 5],
        categoryId: active.id,
        scheduleType: 'interval',
        intervalDays: 3,
        startDate: '2026-12-21',
        precheckEnabled: true,
        precheckContent: '热身',
        postNoteEnabled: true,
        encouragementEnabled: true,
        encouragementText: '坚持',
      );
      await repoA.checkIn(habit, DateTime(2026, 12, 21));
      await repoA.updateCheckInNote(habit, DateTime(2026, 12, 21), '状态好');
      await repoA.checkIn(habit, DateTime(2026, 12, 24));
      await repoA.updateCheckInNote(habit, DateTime(2026, 12, 24), '保留我');
      await repoA.undoCheckIn(habit, DateTime(2026, 12, 24));
      await repoA.flush();
      final daoA = HabitDao(source.db);
      final beforeHabits = await daoA.loadHabits();
      final beforeCheckIns = await daoA.loadCheckIns();
      final beforeCategories = await daoA.loadCategories();
      final raw = await repoA.exportBackup();

      final target = await openTestDatabase();
      final repoB = HabitRepository(target, legacy: FakeLegacyPrefs(null));
      await repoB.load();
      final daoB = HabitDao(target.db);
      await repoB.setSoundEnabled(true);
      await daoB.setMeta('device_id', 'local-B');
      await repoB.restoreFromBackup(raw);

      final afterHabits = await daoB.loadHabits();
      final afterCheckIns = await daoB.loadCheckIns();
      final afterCategories = await daoB.loadCategories();
      expect(afterCategories.length, 2);
      final tombstoneCategory =
          afterCategories.firstWhere((c) => c.deleted);
      expect(tombstoneCategory.id, removed.id);
      expect(tombstoneCategory.deletedAtMs, isNotNull);
      expect(afterHabits.single.categoryId, active.id);
      expect(afterHabits.single.scheduleType, 'interval');
      expect(afterHabits.single.intervalDays, 3);
      expect(afterHabits.single.startDate, '2026-12-21');
      expect(afterHabits.single.endDate, isNull);
      expect(afterHabits.single.weekdays, [1, 3, 5]);
      expect(afterHabits.single.precheckEnabled, true);
      expect(afterHabits.single.precheckContent, '热身');
      expect(afterHabits.single.postNoteEnabled, true);
      expect(afterHabits.single.encouragementEnabled, true);
      expect(afterHabits.single.encouragementText, '坚持');
      expect(afterHabits.single.dirty, true);
      expect(beforeHabits.single.dirty, true);

      expect(afterCheckIns.length, 2);
      final activeRow =
          afterCheckIns.firstWhere((c) => c.dateKey == '2026-12-21');
      final tombstoneRow =
          afterCheckIns.firstWhere((c) => c.dateKey == '2026-12-24');
      final originalActive =
          beforeCheckIns.firstWhere((c) => c.dateKey == '2026-12-21');
      final originalTombstone =
          beforeCheckIns.firstWhere((c) => c.dateKey == '2026-12-24');
      expect(activeRow.note, '状态好');
      expect(activeRow.completedAtMs, originalActive.completedAtMs);
      expect(activeRow.createdAtMs, originalActive.createdAtMs);
      expect(tombstoneRow.deleted, true);
      expect(tombstoneRow.note, '保留我');
      expect(tombstoneRow.createdAtMs, originalTombstone.createdAtMs);
      expect(tombstoneRow.completedAtMs, originalTombstone.completedAtMs);
      expect(afterCheckIns.every((c) => c.dirty), true);
      expect(afterCategories.every((c) => c.dirty), true);
      expect(beforeCategories.length, 2);

      // 本机 meta 保留，不被备份覆盖
      expect(await daoB.getMeta('sound_enabled'), '1');
      expect(repoB.soundEnabled, true);
      expect(await daoB.getMeta('device_id'), 'local-B');

      // 再导出仍为合法 v3
      final again = await repoB.exportBackup();
      final decoded = jsonDecode(again) as Map<String, dynamic>;
      expect(decoded['version'], 4);
      expect(
        ((decoded['data'] as Map)['categories'] as List).length,
        2,
      );
      await repoA.flush();
      await repoB.flush();
    });

    test('恢复后 dirty 全为 1；rev<1 规范为 1，rev>=1 保留', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final raw = _baseValid(
        habits: [_habit(rev: 0, dirty: false)],
        checkIns: [_checkIn(rev: -3, dirty: false)],
        categories: [_category(rev: 0, dirty: false)],
      );
      await repo.restoreFromBackup(raw);
      final dao = HabitDao(db.db);
      final h = (await dao.loadHabits()).single;
      final c = (await dao.loadCheckIns()).single;
      final cat = (await dao.loadCategories()).single;
      expect(h.rev, 1);
      expect(c.rev, 1);
      expect(cat.rev, 1);
      expect(h.dirty, true);
      expect(c.dirty, true);
      expect(cat.dirty, true);

      final kept = _baseValid(
        habits: [_habit(rev: 5, dirty: false)],
        checkIns: [_checkIn(rev: 3, dirty: false)],
        categories: [_category(rev: 2, dirty: false)],
      );
      await repo.restoreFromBackup(kept);
      expect((await dao.loadHabits()).single.rev, 5);
      expect((await dao.loadCheckIns()).single.rev, 3);
      expect((await dao.loadCategories()).single.rev, 2);
      expect((await dao.loadHabits()).single.dirty, true);
      expect((await dao.loadCheckIns()).single.dirty, true);
      expect((await dao.loadCategories()).single.dirty, true);
      await repo.flush();
    });
  });

  group('v3 非法备份校验（写库前拒绝）', () {
    test('parse 逐项拒绝', () {
      Map<String, dynamic> c1() => _checkIn();
      Map<String, dynamic> h1({String? categoryId = 'cat-1'}) =>
          _habit(categoryId: categoryId);
      final cases = <String, String>{
        '缺 categories': _raw(
          habits: [_habit()],
          checkIns: [_checkIn()],
          includeCategories: false,
        ),
        'categories 非数组': jsonEncode({
          'version': 3,
          'data': {
            'habits': [],
            'checkIns': [],
            'categories': {},
          },
        }),
        '缺 habits': _raw(
          checkIns: [],
          categories: [],
          includeHabits: false,
        ),
        'habits 非数组': jsonEncode({
          'version': 3,
          'data': {
            'habits': {},
            'checkIns': [],
            'categories': [],
          },
        }),
        '缺 checkIns': _raw(
          habits: [],
          categories: [],
          includeCheckIns: false,
        ),
        'checkIns 非数组': jsonEncode({
          'version': 3,
          'data': {
            'habits': [],
            'checkIns': {},
            'categories': [],
          },
        }),
        '习惯引用不存在分类': _baseValid(
          habits: [h1(categoryId: 'missing')],
        ),
        '习惯引用已删除分类': _baseValid(
          habits: [h1(categoryId: 'cat-2')],
          categories: [
            _category(),
            _category(id: 'cat-2', name: '旧分类', deletedAt: 10),
          ],
        ),
        '重复分类 id': _baseValid(
          categories: [
            _category(),
            _category(name: '学习'),
          ],
        ),
        '有效分类大小写重名': _baseValid(
          habits: [h1(categoryId: 'cat-1')],
          categories: [
            _category(id: 'cat-1', name: 'Study'),
            _category(id: 'cat-2', name: 'study'),
          ],
        ),
        '有效分类完全重名': _baseValid(
          habits: [h1(categoryId: 'cat-1')],
          categories: [
            _category(id: 'cat-1', name: '健康'),
            _category(id: 'cat-2', name: '健康'),
          ],
        ),
        '分类名称为空': _baseValid(
          habits: [h1(categoryId: null)],
          categories: [_category(name: '   ')],
        ),
        '分类名称超过 20 字': _baseValid(
          habits: [h1(categoryId: null)],
          categories: [_category(name: 'a' * 21)],
        ),
        '分类缺少 deletedAt': () {
          final cat = _category()..remove('deletedAt');
          return _baseValid(habits: [h1(categoryId: null)], categories: [cat]);
        }(),
        'intervalDays=1': _baseValid(
          habits: [
            _habit(
              categoryId: null,
              scheduleType: 'interval',
              intervalDays: 1,
              startDate: '2026-12-21',
            ),
          ],
        ),
        'intervalDays=0': _baseValid(
          habits: [
            _habit(
              categoryId: null,
              scheduleType: 'interval',
              intervalDays: 0,
              startDate: '2026-12-21',
            ),
          ],
        ),
        'intervalDays=366': _baseValid(
          habits: [
            _habit(
              categoryId: null,
              scheduleType: 'interval',
              intervalDays: 366,
              startDate: '2026-12-21',
            ),
          ],
        ),
        'intervalDays 为字符串': _baseValid(
          habits: [
            _habit(
              categoryId: null,
              scheduleType: 'interval',
              intervalDays: '2',
              startDate: '2026-12-21',
            ),
          ],
        ),
        'interval 缺 startDate': _baseValid(
          habits: [
            _habit(
              categoryId: null,
              scheduleType: 'interval',
              intervalDays: 2,
            ),
          ],
        ),
        'interval startDate 非法': _baseValid(
          habits: [
            _habit(
              categoryId: null,
              scheduleType: 'interval',
              intervalDays: 2,
              startDate: '2026-02-30',
            ),
          ],
        ),
        'endDate 早于 startDate': _baseValid(
          habits: [
            _habit(
              categoryId: null,
              scheduleType: 'interval',
              intervalDays: 2,
              startDate: '2026-12-21',
              endDate: '2026-12-20',
            ),
          ],
        ),
        'weekdays 模式带 intervalDays': _baseValid(
          habits: [h1(categoryId: null)..['intervalDays'] = 2],
        ),
        'weekdays 模式带 startDate': _baseValid(
          habits: [h1(categoryId: null)..['startDate'] = '2026-12-21'],
        ),
        '非法 scheduleType': _baseValid(
          habits: [h1(categoryId: null)..['scheduleType'] = 'monthly'],
        ),
        'precheckEnabled=true 且内容空': _baseValid(
          habits: [
            h1(categoryId: null)
              ..['precheckEnabled'] = true
              ..['precheckContent'] = '  ',
          ],
        ),
        'encouragementEnabled=true 且文本空': _baseValid(
          habits: [
            h1(categoryId: null)
              ..['encouragementEnabled'] = true
              ..['encouragementText'] = '',
          ],
        ),
        'precheckContent 超过 500 字': _baseValid(
          habits: [h1(categoryId: null)..['precheckContent'] = 'a' * 501],
        ),
        'encouragementText 超过 60 字': _baseValid(
          habits: [h1(categoryId: null)..['encouragementText'] = 'a' * 61],
        ),
        'precheckEnabled 非布尔': _baseValid(
          habits: [h1(categoryId: null)..['precheckEnabled'] = 1],
        ),
        'note 超过 500 字': _baseValid(
          checkIns: [c1()..['note'] = 'a' * 501],
        ),
        'note 非字符串': _baseValid(
          checkIns: [c1()..['note'] = 123],
        ),
        '重复习惯 id': _baseValid(
          habits: [h1(), h1()],
        ),
        '重复打卡 id': _baseValid(
          checkIns: [_checkIn(), _checkIn(date: '2026-12-22')],
        ),
        '重复 (habitId,date)': _baseValid(
          checkIns: [
            _checkIn(id: 'c1'),
            _checkIn(id: 'c2'),
          ],
        ),
        '孤儿打卡': _baseValid(
          checkIns: [_checkIn(habitId: 'missing')],
        ),
        '非法日期 2026-02-30': _baseValid(
          checkIns: [_checkIn(date: '2026-02-30')],
        ),
        'completedAtMs 非整数': _baseValid(
          checkIns: [c1()..['completedAtMs'] = '2000'],
        ),
        'createdAtMs 非整数': _baseValid(
          checkIns: [c1()..['createdAtMs'] = '1000'],
        ),
      };
      for (final entry in cases.entries) {
        expect(
          () => BackupCodec.parse(entry.value, nowMs: 9999),
          throwsA(isA<FormatException>()),
          reason: entry.key,
        );
      }
    });

    test('completedAtMs 缺失或 null 时取 createdAtMs（合法默认）', () {
      final missing = _checkIn()..remove('completedAtMs');
      final p1 = BackupCodec.parse(
        _baseValid(checkIns: [missing]),
        nowMs: 9999,
      );
      expect(p1.checkIns.single.completedAtMs, 1000);
      final p2 = BackupCodec.parse(
        _baseValid(checkIns: [_checkIn(completedAtMs: null)]),
        nowMs: 9999,
      );
      expect(p2.checkIns.single.completedAtMs, 1000);
    });

    test('非法 v3 全部拒绝且现有数据、缓存、通知不变', () async {
      final seeded = await _seededRepo();
      var notifications = 0;
      seeded.repo.addListener(() => notifications++);
      final before = await _snapshot(seeded.db.db);

      final invalids = [
        _baseValid(
          habits: [_habit(categoryId: 'missing')],
          checkIns: [],
        ),
        _baseValid(
          checkIns: [_checkIn(habitId: 'missing')],
        ),
        _baseValid(
          habits: [
            _habit(
              categoryId: 'cat-1',
              scheduleType: 'interval',
              intervalDays: 1,
              startDate: '2026-12-21',
            ),
          ],
        ),
        _baseValid(
          habits: [
            _habit(categoryId: 'cat-1', precheckEnabled: true, precheckContent: ''),
          ],
        ),
        _raw(
          habits: [_habit()],
          checkIns: [],
          includeCategories: false,
        ),
      ];
      for (final raw in invalids) {
        await expectLater(
          seeded.repo.restoreFromBackup(raw),
          throwsA(isA<FormatException>()),
        );
      }
      expect(await _snapshot(seeded.db.db), before);
      expect(notifications, 0);
      expect(seeded.repo.activeHabits.length, 1);
      expect(seeded.repo.activeCategories.length, 1);
    });

    test('拒绝 v5 与其它非法版本', () {
      for (final raw in [
        _raw(version: 5),
        jsonEncode({'version': '3', 'data': {}}),
        jsonEncode({'version': null, 'data': {}}),
        '{}',
        '{not-json',
      ]) {
        expect(
          () => BackupCodec.parse(raw, nowMs: 1000),
          throwsA(isA<FormatException>()),
        );
      }
    });
  });

  group('空备份保护', () {
    test('空 v3 默认拒绝；仅分类不算空；allowEmpty 清空三表', () async {
      final seeded = await _seededRepo();
      var notifications = 0;
      seeded.repo.addListener(() => notifications++);
      final before = await _snapshot(seeded.db.db);

      final emptyPreview = seeded.repo.previewBackup(_raw(), nowMs: 1000);
      expect(emptyPreview.isEmpty, true);
      expect(emptyPreview.categoryCount, 0);
      expect(emptyPreview.version, 3);
      await expectLater(
        seeded.repo.restoreFromBackup(_raw()),
        throwsA(isA<FormatException>()),
      );
      expect(await _snapshot(seeded.db.db), before);
      expect(notifications, 0);

      final onlyCategory = _raw(
        habits: [],
        checkIns: [],
        categories: [_category(id: 'only-cat', name: '健康')],
      );
      final preview = seeded.repo.previewBackup(onlyCategory, nowMs: 1000);
      expect(preview.isEmpty, false);
      expect(preview.categoryCount, 1);
      await seeded.repo.restoreFromBackup(onlyCategory);
      expect(seeded.repo.activeHabits, isEmpty);
      expect(await seeded.dao.loadHabits(), isEmpty);
      expect(await seeded.dao.loadCheckIns(), isEmpty);
      expect((await seeded.dao.loadCategories()).length, 1);

      await seeded.repo.restoreFromBackup(_raw(), allowEmpty: true);
      expect(await seeded.dao.loadHabits(), isEmpty);
      expect(await seeded.dao.loadCheckIns(), isEmpty);
      expect(await seeded.dao.loadCategories(), isEmpty);
    });
  });

  group('恢复事务回滚（D-07）', () {
    test('中途失败完整回滚，缓存与通知不变；修复后重试成功', () async {
      final seeded = await _seededRepo();
      var notifications = 0;
      seeded.repo.addListener(() => notifications++);
      final before = await _snapshot(seeded.db.db);

      await seeded.db.db.execute('''
        CREATE TRIGGER fail_restore BEFORE INSERT ON categories
        BEGIN
          SELECT RAISE(ABORT, 'simulated failure');
        END
      ''');
      final incoming = _baseValid(
        habits: [_habit(id: 'new-h', name: '新习惯', categoryId: 'cat-1')],
        checkIns: [_checkIn(id: 'new-c', habitId: 'new-h')],
        categories: [_category(id: 'cat-1', name: '新分类')],
      );
      await expectLater(
        seeded.repo.restoreFromBackup(incoming),
        throwsA(isA<DatabaseException>()),
      );
      expect(await _snapshot(seeded.db.db), before);
      expect(notifications, 0);
      expect(seeded.repo.activeHabits.single.name, '原有习惯');
      expect(seeded.repo.activeCategories.single.name, '健康');

      await seeded.db.db.execute('DROP TRIGGER fail_restore');
      await seeded.repo.restoreFromBackup(incoming);
      final habits = await seeded.dao.loadHabits();
      final checkIns = await seeded.dao.loadCheckIns();
      final categories = await seeded.dao.loadCategories();
      expect(habits.single.name, '新习惯');
      expect(checkIns.single.habitId, 'new-h');
      expect(categories.single.name, '新分类');
      expect(habits.every((h) => h.dirty), true);
      expect(checkIns.every((c) => c.dirty), true);
      expect(categories.every((c) => c.dirty), true);
    });
  });

  group('时间戳归一化', () {
    Future<CheckIn> restoreAndReadCheckIn(String raw) async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      await repo.restoreFromBackup(raw);
      final dao = HabitDao(db.db);
      return (await dao.loadCheckIns()).single;
    }

    test('v3 createdAtMs=1000、completedAtMs=500：不拒绝，恢复后两字段均为 1000',
        () async {
      final raw = _baseValid(
        habits: [_habit(categoryId: null)],
        checkIns: [_checkIn(createdAtMs: 1000, completedAtMs: 500)],
        categories: [],
      );
      // parse 不因原始 completedAtMs < createdAtMs 而拒绝
      final parsed = BackupCodec.parse(raw, nowMs: 9999);
      expect(parsed.checkIns.single.createdAtMs, 1000);
      expect(parsed.checkIns.single.completedAtMs, 500);
      // 恢复时按 max(completedAtMs, createdAtMs) 归一化
      final c = await restoreAndReadCheckIn(raw);
      expect(c.createdAtMs, 1000);
      expect(c.completedAtMs, 1000);
      expect(c.completedAtMs, greaterThanOrEqualTo(c.createdAtMs));
    });

    test('v3 createdAtMs=0、completedAtMs=1：归一化后 created>0 且 completed>=created',
        () async {
      final raw = _baseValid(
        habits: [_habit(categoryId: null)],
        checkIns: [_checkIn(createdAtMs: 0, completedAtMs: 1)],
        categories: [],
      );
      final c = await restoreAndReadCheckIn(raw);
      expect(c.createdAtMs, greaterThan(0));
      expect(c.completedAtMs, greaterThanOrEqualTo(c.createdAtMs));
      expect(c.completedAtMs, c.createdAtMs);
    });

    test('v3 createdAtMs=0 且 completedAtMs=0 或缺失：两列都为兜底时间', () async {
      for (final raw in [
        _baseValid(
          habits: [_habit(categoryId: null)],
          checkIns: [_checkIn(createdAtMs: 0, completedAtMs: 0)],
          categories: [],
        ),
        () {
          final c = _checkIn(createdAtMs: 0);
          c.remove('completedAtMs');
          return _baseValid(
            habits: [_habit(categoryId: null)],
            checkIns: [c],
            categories: [],
          );
        }(),
      ]) {
        final c = await restoreAndReadCheckIn(raw);
        expect(c.createdAtMs, greaterThan(0));
        expect(c.completedAtMs, c.createdAtMs);
      }
    });

    test('v3 createdAtMs=0、completedAtMs 为较大合法值：保留合法完成时间', () async {
      const completed = 5000000000000;
      final raw = _baseValid(
        habits: [_habit(categoryId: null)],
        checkIns: [_checkIn(createdAtMs: 0, completedAtMs: completed)],
        categories: [],
      );
      final c = await restoreAndReadCheckIn(raw);
      expect(c.createdAtMs, greaterThan(0));
      expect(c.createdAtMs, lessThan(completed));
      expect(c.completedAtMs, completed);
      expect(c.completedAtMs, greaterThanOrEqualTo(c.createdAtMs));
    });

    test('v1 打卡 createdAtMs=0 恢复后 created>0 且 completed>=created', () async {
      final raw = jsonEncode({
        'version': 1,
        'data': {
          'habits': [
            {
              'id': 'h1',
              'name': '旧习惯',
              'weekdays': [1, 2, 3],
            },
          ],
          'checkIns': [
            {
              'id': 'c1',
              'habitId': 'h1',
              'date': '2026-12-21',
              'createdAtMs': 0,
            },
          ],
        },
      });
      final c = await restoreAndReadCheckIn(raw);
      expect(c.createdAtMs, greaterThan(0));
      expect(c.completedAtMs, greaterThanOrEqualTo(c.createdAtMs));
    });

    test('底层 replaceAll 对 completedAtMs < createdAtMs 向上取齐', () async {
      final app = await openTestDatabase();
      final dao = HabitDao(app.db);
      await dao.replaceAll(
        habits: [
          Habit(
            id: 'h1',
            name: '习惯',
            iconCodePoint: 0,
            colorValue: 0,
            weekdays: [1],
            createdAtMs: 1000,
            updatedAtMs: 1000,
          ),
        ],
        checkIns: [
          CheckIn(
            id: 'c1',
            habitId: 'h1',
            dateKey: '2026-12-21',
            createdAtMs: 5000,
            completedAtMs: 100,
            updatedAtMs: 1000,
          ),
        ],
        categories: [],
      );
      final c = (await dao.findCheckIn('h1', '2026-12-21'))!;
      expect(c.createdAtMs, 5000);
      expect(c.completedAtMs, 5000);
      expect(c.completedAtMs, greaterThanOrEqualTo(c.createdAtMs));
      await app.close();
    });
  });

  group('本机设置与 meta 不被备份覆盖', () {
    test('恢复含 meta.sound_enabled/deviceId 的 v3 时不覆盖本机值', () async {
      final seeded = await _seededRepo();
      await seeded.repo.setSoundEnabled(true);
      await seeded.dao.setMeta('device_id', 'local-device');
      final raw = _baseValid(
        meta: {'deviceId': 'other-device', 'sound_enabled': '0'},
      );
      await seeded.repo.restoreFromBackup(raw);
      expect(await seeded.dao.getMeta('sound_enabled'), '1');
      expect(seeded.repo.soundEnabled, true);
      expect(await seeded.dao.getMeta('device_id'), 'local-device');
    });
  });
}

