import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/habit.dart';

const _uuid = Uuid();

String newUuid() => _uuid.v4();

/// 数据访问层：所有 SQL 集中在 DAO 中，禁止 UI 层直接操作数据库。
/// 每个写方法都在 SQLite 事务内完成，并统一维护 rev / dirty / updated_at。
class HabitDao {
  HabitDao(this.db);

  final Database db;

  // ---------------------------------------------------------------------------
  // 行映射
  // ---------------------------------------------------------------------------

  static Habit _habitFromRow(Map<String, Object?> row) {
    final weekdays = (row['weekdays'] as String? ?? '')
        .split(',')
        .where((s) => s.isNotEmpty)
        .map(int.parse)
        .toList()
      ..sort();
    return Habit(
      id: row['id'] as String,
      name: row['name'] as String? ?? '',
      iconCodePoint: row['icon_code_point'] as int? ?? 0,
      colorValue: row['color_value'] as int? ?? 0,
      weekdays: weekdays.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : weekdays,
      reminder: row['reminder'] as String? ?? '',
      note: row['note'] as String? ?? '',
      archived: (row['archived'] as int? ?? 0) != 0,
      createdAtMs: row['created_at'] as int? ?? 0,
      updatedAtMs: row['updated_at'] as int? ?? 0,
      rev: row['rev'] as int? ?? 1,
      dirty: (row['dirty'] as int? ?? 1) != 0,
      deletedAtMs: row['deleted_at'] as int?,
    );
  }

  static Map<String, Object?> _habitToRow(Habit h) => {
        'id': h.id,
        'name': h.name,
        'icon_code_point': h.iconCodePoint,
        'color_value': h.colorValue,
        'weekdays': h.weekdays.join(','),
        'reminder': h.reminder,
        'note': h.note,
        'archived': h.archived ? 1 : 0,
        'created_at': h.createdAtMs,
        'updated_at': h.updatedAtMs,
        'rev': h.rev,
        'dirty': h.dirty ? 1 : 0,
        'deleted_at': h.deletedAtMs,
      };

  static CheckIn _checkInFromRow(Map<String, Object?> row) => CheckIn(
        id: row['id'] as String,
        habitId: row['habit_id'] as String,
        dateKey: row['date'] as String,
        createdAtMs: row['created_at'] as int? ?? 0,
        updatedAtMs: row['updated_at'] as int? ?? 0,
        rev: row['rev'] as int? ?? 1,
        dirty: (row['dirty'] as int? ?? 1) != 0,
        deletedAtMs: row['deleted_at'] as int?,
      );

  static Map<String, Object?> _checkInToRow(CheckIn c) => {
        'id': c.id,
        'habit_id': c.habitId,
        'date': c.dateKey,
        'created_at': c.createdAtMs,
        'updated_at': c.updatedAtMs,
        'rev': c.rev,
        'dirty': c.dirty ? 1 : 0,
        'deleted_at': c.deletedAtMs,
      };

  // ---------------------------------------------------------------------------
  // 读
  // ---------------------------------------------------------------------------

  Future<List<Habit>> loadHabits() async {
    final rows = await db.query('habits', orderBy: 'created_at ASC');
    return rows.map(_habitFromRow).toList();
  }

  /// 加载所有打卡记录（含 tombstone），由仓库层过滤 deleted_at IS NULL。
  Future<List<CheckIn>> loadCheckIns() async {
    final rows = await db.query('check_ins',
        orderBy: 'habit_id ASC, date ASC');
    return rows.map(_checkInFromRow).toList();
  }

  Future<Habit?> findHabit(String id) async {
    final rows =
        await db.query('habits', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : _habitFromRow(rows.first);
  }

  Future<CheckIn?> findCheckIn(String habitId, String date) async {
    final rows = await db.query(
      'check_ins',
      where: 'habit_id = ? AND date = ?',
      whereArgs: [habitId, date],
      limit: 1,
    );
    return rows.isEmpty ? null : _checkInFromRow(rows.first);
  }

  // ---------------------------------------------------------------------------
  // 写（均在事务内）
  // ---------------------------------------------------------------------------

  Future<void> insertHabit(Habit habit) async {
    await db.transaction((txn) async {
      await txn.insert('habits', _habitToRow(habit),
          conflictAlgorithm: ConflictAlgorithm.ignore);
    });
  }

  /// 更新习惯业务字段，自增 rev、置 dirty=1。
  Future<Habit?> updateHabit(Habit habit) async {
    return db.transaction((txn) async {
      final rows = await txn.query('habits',
          where: 'id = ?', whereArgs: [habit.id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _habitFromRow(rows.first);
      final now = DateTime.now().millisecondsSinceEpoch;
      final next = habit.copyWith(
        createdAtMs: old.createdAtMs,
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
      );
      await txn.update('habits', _habitToRow(next),
          where: 'id = ?', whereArgs: [habit.id]);
      return next;
    });
  }

  /// 归档/恢复归档。
  Future<Habit?> setArchived(String id, bool archived) async {
    return db.transaction((txn) async {
      final rows = await txn.query('habits',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _habitFromRow(rows.first);
      final now = DateTime.now().millisecondsSinceEpoch;
      final next = old.copyWith(
        archived: archived,
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
      );
      await txn.update('habits', _habitToRow(next),
          where: 'id = ?', whereArgs: [id]);
      return next;
    });
  }

  /// 软删除：写入 deleted_at tombstone。
  Future<Habit?> softDeleteHabit(String id) async {
    return db.transaction((txn) async {
      final rows = await txn.query('habits',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _habitFromRow(rows.first);
      if (old.deleted) return old;
      final now = DateTime.now().millisecondsSinceEpoch;
      final next = old.copyWith(
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
        deletedAtMs: now,
      );
      await txn.update('habits', _habitToRow(next),
          where: 'id = ?', whereArgs: [id]);
      return next;
    });
  }

  /// 打卡/撤销打卡：存在则翻转 tombstone，不存在则插入。
  /// 返回更新后的记录；记录未变化时返回 null（例如对不存在的记录 undo）。
  Future<CheckIn?> toggleCheckIn(String habitId, String date) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'check_ins',
        where: 'habit_id = ? AND date = ?',
        whereArgs: [habitId, date],
        limit: 1,
      );
      if (rows.isEmpty) {
        final created = CheckIn(
          id: newUuid(),
          habitId: habitId,
          dateKey: date,
          createdAtMs: now,
          updatedAtMs: now,
        );
        await txn.insert('check_ins', _checkInToRow(created));
        return created;
      }
      final old = _checkInFromRow(rows.first);
      final next = old.deleted
          ? old.copyWith(
              clearDeletedAt: true,
              rev: old.rev + 1,
              dirty: true,
              updatedAtMs: now,
            )
          : old.copyWith(
              deletedAtMs: now,
              rev: old.rev + 1,
              dirty: true,
              updatedAtMs: now,
            );
      await txn.update('check_ins', _checkInToRow(next),
          where: 'id = ?', whereArgs: [old.id]);
      return next;
    });
  }

  /// 显式撤销打卡（若当前本来未打卡则不产生变更）。
  Future<CheckIn?> undoCheckIn(String habitId, String date) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'check_ins',
        where: 'habit_id = ? AND date = ? AND deleted_at IS NULL',
        whereArgs: [habitId, date],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      final old = _checkInFromRow(rows.first);
      final next = old.copyWith(
        deletedAtMs: now,
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
      );
      await txn.update('check_ins', _checkInToRow(next),
          where: 'id = ?', whereArgs: [old.id]);
      return next;
    });
  }

  /// 整库替换（仅用于 restoreFromBackup）：清空三张业务表后导入，
  /// 整个替换在一个事务内完成，失败自动回滚。
  Future<void> replaceAll({
    required List<Habit> habits,
    required List<CheckIn> checkIns,
  }) async {
    await db.transaction((txn) async {
      await txn.delete('check_ins');
      await txn.delete('habits');
      for (final habit in habits) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final row = _habitToRow(habit.copyWith(
          rev: habit.rev < 1 ? 1 : habit.rev,
          dirty: true,
          updatedAtMs: habit.updatedAtMs == 0 ? now : habit.updatedAtMs,
          createdAtMs: habit.createdAtMs == 0 ? now : habit.createdAtMs,
        ));
        await txn.insert('habits', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final c in checkIns) {
        final now = DateTime.now().millisecondsSinceEpoch;
        await txn.insert(
          'check_ins',
          _checkInToRow(c.copyWith(
            rev: c.rev < 1 ? 1 : c.rev,
            dirty: true,
            updatedAtMs: c.updatedAtMs == 0 ? now : c.updatedAtMs,
            createdAtMs: c.createdAtMs == 0 ? now : c.createdAtMs,
          )),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  // ---------------------------------------------------------------------------
  // meta
  // ---------------------------------------------------------------------------

  Future<String?> getMeta(String key) async {
    final rows = await db
        .query('meta', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String value) async {
    await db.insert(
      'meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 确保设备标识存在；在事务内完成，避免并发首次启动生成两个。
  Future<String> ensureDeviceId() async {
    return db.transaction((txn) async {
      final rows = await txn.query('meta',
          where: 'key = ?', whereArgs: ['device_id'], limit: 1);
      if (rows.isNotEmpty) {
        return rows.first['value'] as String;
      }
      final id = newUuid();
      await txn.insert('meta', {'key': 'device_id', 'value': id},
          conflictAlgorithm: ConflictAlgorithm.replace);
      return id;
    });
  }
}

/// 字段扩展放在模型 copyWith 的语义说明处：
/// CheckIn.copyWith 的 deletedAtMs 允许显式清空（tombstone 恢复）。
extension CheckInCopy on CheckIn {
  CheckIn copyWith({
    int? createdAtMs,
    int? updatedAtMs,
    int? rev,
    bool? dirty,
    int? deletedAtMs,
    bool clearDeletedAt = false,
  }) {
    return CheckIn(
      id: id,
      habitId: habitId,
      dateKey: dateKey,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rev: rev ?? this.rev,
      dirty: dirty ?? this.dirty,
      deletedAtMs: clearDeletedAt ? null : (deletedAtMs ?? this.deletedAtMs),
    );
  }
}
