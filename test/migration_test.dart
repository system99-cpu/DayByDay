import 'dart:convert';

import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/db/migrator.dart';
import 'package:sqflite/sqflite.dart' show DatabaseException;
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_utils.dart';

String _legacyV1() => jsonEncode({
      'version': 1,
      'data': {
        'habits': [
          {
            'id': 'legacy-habit-1',
            'name': '早起',
            'iconCodePoint': 0xe000,
            'colorValue': 0xFF6C8CFF,
            'weekdays': [1, 2, 3, 4, 5],
            'reminder': '07:00',
            'note': '旧版数据',
            'createdAtMs': 1000,
            'updatedAtMs': 2000,
            'archived': false,
            'deleted': false,
          },
          {
            // 旧数据可能缺 id：迁移时应补 UUID
            'name': '阅读',
            'weekdays': [6, 7],
            'createdAtMs': 3000,
            'updatedAtMs': 4000,
          },
        ],
        'checkIns': {
          'legacy-habit-1': ['2026-12-20', '2026-12-21'],
        },
      },
    });

void main() {
  test('SharedPreferences v1 数据迁移到 SQLite（一次性且可重复）', () async {
    final db = await openTestDatabase();
    final legacy = FakeLegacyPrefs(_legacyV1());
    final repo = HabitRepository(db, legacy: legacy);
    await repo.load();

    // 旧数据完整迁移
    expect(repo.activeHabits.length, 2);
    final migrated = repo.activeHabits.firstWhere((h) => h.name == '早起');
    expect(migrated.id, 'legacy-habit-1');
    expect(migrated.weekdays, [1, 2, 3, 4, 5]);
    expect(migrated.reminder, '07:00');
    expect(repo.isChecked(migrated, DateTime(2026, 12, 21)), true);
    expect(repo.isChecked(migrated, DateTime(2026, 12, 20)), true);
    final generated = repo.activeHabits.firstWhere((h) => h.name == '阅读');
    expect(generated.id, isNotEmpty);
    expect(generated.id.length, 36);

    // 所有迁移记录带同步预留字段
    final dao = HabitDao(db.db);
    for (final h in await dao.loadHabits()) {
      expect(h.rev, greaterThanOrEqualTo(1));
      expect(h.dirty, true);
      expect(h.createdAtMs, greaterThan(0));
      expect(h.updatedAtMs, greaterThan(0));
    }
    final checkIns = await dao.loadCheckIns();
    expect(checkIns.length, 2);
    for (final c in checkIns) {
      expect(c.id.length, 36);
      expect(c.deletedAtMs, isNull);
      expect(c.rev, 1);
      expect(c.dirty, true);
    }

    // 标记已写入
    expect(await dao.getMeta(Migrator.migratedKey), '1');

    // 重复执行迁移：跳过读取旧数据，不产生重复
    legacy.readCalled = false;
    await Migrator.run(db: db.db, legacy: legacy, nowMs: 9999);
    await Migrator.run(db: db.db, legacy: legacy, nowMs: 9999);
    expect(legacy.readCalled, false);
    expect((await dao.loadHabits()).length, 2);
    expect((await dao.loadCheckIns()).length, 2);

    // 再次打开同一个数据库文件（同 db 实例）并加载，数据不重复
    await repo.load();
    expect(repo.activeHabits.length, 2);
    await repo.flush();
  });

  test('无旧数据（全新安装）直接写完成标记', () async {
    final db = await openTestDatabase();
    final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
    await repo.load();
    expect(await HabitDao(db.db).getMeta(Migrator.migratedKey), '1');
    expect(repo.activeHabits, isEmpty);
  });

  test('旧数据损坏：迁移不写完成标记，不丢旧 key，下次可重试', () async {
    final db = await openTestDatabase();
    final legacy = FakeLegacyPrefs('{not-json');
    final repo = HabitRepository(db, legacy: legacy);
    await repo.load();

    final dao = HabitDao(db.db);
    expect(await dao.getMeta(Migrator.migratedKey), isNull);
    expect(await dao.loadHabits(), isEmpty);
    expect(legacy.raw, isNotNull); // 测试替身模拟旧 key 保留

    // 修复旧数据后重试：可成功迁移
    final fixed = FakeLegacyPrefs(_legacyV1());
    await Migrator.run(
        db: db.db, legacy: fixed, nowMs: 5000);
    expect(await dao.getMeta(Migrator.migratedKey), '1');
    expect((await dao.loadHabits()).length, 2);
    expect((await dao.loadCheckIns()).length, 2);
  });

  test('迁移事务失败回滚：不写完成标记，无半成品，重试后成功', () async {
    final db = await openTestDatabase();
    // 用 SQLite 触发器强制 check_ins 插入失败，精确验证事务回滚。
    await db.db.execute('''
      CREATE TRIGGER fail_checkin BEFORE INSERT ON check_ins
      BEGIN
        SELECT RAISE(ABORT, 'simulated failure');
      END
    ''');
    final legacy = FakeLegacyPrefs(_legacyV1());
    final dao = HabitDao(db.db);

    await expectLater(
      Migrator.run(db: db.db, legacy: legacy, nowMs: 1000),
      throwsA(isA<DatabaseException>()),
    );
    // 事务回滚：无半成品、无完成标记
    await db.db.execute('DROP TRIGGER fail_checkin');
    expect(await dao.loadHabits(), isEmpty);
    expect(await dao.loadCheckIns(), isEmpty);
    expect(await dao.getMeta(Migrator.migratedKey), isNull);

    // 修复后重试成功，数据完整且不重复
    await Migrator.run(db: db.db, legacy: legacy, nowMs: 2000);
    expect(await dao.getMeta(Migrator.migratedKey), '1');
    expect((await dao.loadHabits()).length, 2);
    expect((await dao.loadCheckIns()).length, 2);

    // 完成标记丢失时重跑：INSERT OR IGNORE 不产生重复
    await db.db.delete('meta',
        where: 'key = ?', whereArgs: [Migrator.migratedKey]);
    await Migrator.run(db: db.db, legacy: legacy, nowMs: 3000);
    expect(await dao.getMeta(Migrator.migratedKey), '1');
    expect((await dao.loadHabits()).length, 2);
    expect((await dao.loadCheckIns()).length, 2);
  });

  test('v2 备份恢复与 v1 旧备份恢复', () async {
    // v1 备份恢复（restoreFromBackup 兼容旧格式）
    final repo = await openTestRepository();
    await repo.restoreFromBackup(_legacyV1());
    expect(repo.activeHabits.length, 2);
    final h = repo.activeHabits.firstWhere((x) => x.id == 'legacy-habit-1');
    expect(repo.isChecked(h, DateTime(2026, 12, 20)), true);

    // 导出为 v3 且含同步预留字段与新增字段
    final v3Raw = await repo.exportBackup();
    final decoded = jsonDecode(v3Raw) as Map<String, dynamic>;
    expect(decoded['version'], 4);
    final data = decoded['data'] as Map<String, dynamic>;
    final habits = data['habits'] as List;
    expect((habits.first as Map)['rev'], isA<int>());
    expect((habits.first as Map)['dirty'], true);
    expect((habits.first as Map).containsKey('deletedAt'), true);
    expect(data['categories'], isA<List>());
    final checkIns = data['checkIns'] as List;
    expect((checkIns.first as Map).keys, containsAll([
      'id',
      'habitId',
      'date',
      'createdAtMs',
      'completedAtMs',
      'updatedAtMs',
      'rev',
      'dirty',
      'deletedAt',
      'note',
    ]));

    // 恢复到新库：数据一致，全部 dirty=1
    final restored = await openTestRepository();
    await restored.restoreFromBackup(v3Raw);
    expect(restored.activeHabits.length, 2);
    final rh = restored.activeHabits.firstWhere((x) => x.id == 'legacy-habit-1');
    expect(restored.isChecked(rh, DateTime(2026, 12, 20)), true);
    await restored.flush();

    // mergeFromRemote 本阶段显式未启用
    expect(() => restored.mergeFromRemote(v3Raw), throwsUnimplementedError);
  });
}
