import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/category.dart';
import '../models/habit.dart';

const _uuid = Uuid();

String newUuid() => _uuid.v4();

/// 打卡写入结果：区分首次打卡、已打卡（幂等）与复活 tombstone。
class CheckInResult {
  const CheckInResult({
    required this.checkIn,
    required this.alreadyChecked,
    required this.revived,
  });

  final CheckIn checkIn;
  final bool alreadyChecked;
  final bool revived;
}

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
    final rawScheduleType = row['schedule_type'] as String? ?? 'weekdays';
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
      categoryId: row['category_id'] as String?,
      scheduleType: rawScheduleType == 'interval' ? 'interval' : 'weekdays',
      intervalDays: row['interval_days'] as int?,
      startDate: row['start_date'] as String?,
      endDate: row['end_date'] as String?,
      precheckEnabled: (row['precheck_enabled'] as int? ?? 0) != 0,
      precheckContent: row['precheck_content'] as String? ?? '',
      postNoteEnabled: (row['post_note_enabled'] as int? ?? 0) != 0,
      encouragementEnabled:
          (row['encouragement_enabled'] as int? ?? 0) != 0,
      encouragementText: row['encouragement_text'] as String? ?? '',
      dailyTargetCount: row['daily_target_count'] as int? ?? 1,
      reminderTimes: row['reminder_times'] as String? ?? '[]',
      reminderSoundUri: row['reminder_sound_uri'] as String?,
      reminderSoundName: row['reminder_sound_name'] as String?,
      timePeriod: row['time_period'] as String?,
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
        'category_id': h.categoryId,
        'schedule_type': h.scheduleType,
        'interval_days': h.intervalDays,
        'start_date': h.startDate,
        'end_date': h.endDate,
        'precheck_enabled': h.precheckEnabled ? 1 : 0,
        'precheck_content': h.precheckContent,
        'post_note_enabled': h.postNoteEnabled ? 1 : 0,
        'encouragement_enabled': h.encouragementEnabled ? 1 : 0,
        'encouragement_text': h.encouragementText,
        'daily_target_count': h.dailyTargetCount,
        'reminder_times': h.reminderTimes,
        'reminder_sound_uri': h.reminderSoundUri,
        'reminder_sound_name': h.reminderSoundName,
        'time_period': h.timePeriod,
      };

  static CheckIn _checkInFromRow(Map<String, Object?> row) => CheckIn(
        id: row['id'] as String,
        habitId: row['habit_id'] as String,
        dateKey: row['date'] as String,
        createdAtMs: row['created_at'] as int? ?? 0,
        completedAtMs: row['completed_at'] as int? ?? 0,
        updatedAtMs: row['updated_at'] as int? ?? 0,
        rev: row['rev'] as int? ?? 1,
        dirty: (row['dirty'] as int? ?? 1) != 0,
        deletedAtMs: row['deleted_at'] as int?,
        note: row['note'] as String? ?? '',
        quantity: row['quantity'] as int? ?? 1,
      );

  static Map<String, Object?> _checkInToRow(CheckIn c) => {
        'id': c.id,
        'habit_id': c.habitId,
        'date': c.dateKey,
        'created_at': c.createdAtMs,
        'completed_at': c.completedAtMs,
        'updated_at': c.updatedAtMs,
        'rev': c.rev,
        'dirty': c.dirty ? 1 : 0,
        'deleted_at': c.deletedAtMs,
        'note': c.note,
        'quantity': c.quantity,
      };

  static Category _categoryFromRow(Map<String, Object?> row) => Category(
        id: row['id'] as String,
        name: row['name'] as String? ?? '',
        sortOrder: row['sort_order'] as int? ?? 0,
        createdAtMs: row['created_at'] as int? ?? 0,
        updatedAtMs: row['updated_at'] as int? ?? 0,
        rev: row['rev'] as int? ?? 1,
        dirty: (row['dirty'] as int? ?? 1) != 0,
        deletedAtMs: row['deleted_at'] as int?,
      );

  static Map<String, Object?> _categoryToRow(Category c) => {
        'id': c.id,
        'name': c.name,
        'sort_order': c.sortOrder,
        'created_at': c.createdAtMs,
        'updated_at': c.updatedAtMs,
        'rev': c.rev,
        'dirty': c.dirty ? 1 : 0,
        'deleted_at': c.deletedAtMs,
      };

  static String _validateCategoryName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const FormatException('分类名称不能为空');
    if (trimmed.length > 20) {
      throw const FormatException('分类名称不能超过 20 个字符');
    }
    return trimmed;
  }

  static Future<void> _ensureCategoryNameUnique(
    DatabaseExecutor txn,
    String name, {
    String? excludeId,
  }) async {
    final rows = await txn.rawQuery(
      'SELECT id FROM categories WHERE deleted_at IS NULL '
      'AND name = ? COLLATE NOCASE'
      '${excludeId == null ? '' : ' AND id <> ?'}',
      [name, ?excludeId],
    );
    if (rows.isNotEmpty) {
      throw const FormatException('分类名称已存在');
    }
  }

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

  Future<List<CheckIn>> findCheckInsByHabitDate(
      String habitId, String date) async {
    final rows = await db.query(
      'check_ins',
      where: 'habit_id = ? AND date = ?',
      whereArgs: [habitId, date],
    );
    return rows.map(_checkInFromRow).toList();
  }

  Future<List<HabitTargetHistory>> loadTargetHistory() async {
    final rows = await db.query('habit_target_history');
    return rows
        .map((r) => HabitTargetHistory(
              id: r['id'] as int? ?? 0,
              habitId: r['habit_id'] as String,
              dailyTargetCount: r['daily_target_count'] as int? ?? 1,
              effectiveDate: r['effective_date'] as String,
              createdAtMs: r['created_at'] as int? ?? 0,
            ))
        .toList();
  }

  /// 加载全部分类（含 tombstone），按 sort_order/created_at/id 稳定排序。
  Future<List<Category>> loadCategories() async {
    final rows = await db.query(
      'categories',
      orderBy: 'sort_order ASC, created_at ASC, id ASC',
    );
    return rows.map(_categoryFromRow).toList();
  }

  Future<Category?> findCategory(String id) async {
    final rows = await db.query('categories',
        where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : _categoryFromRow(rows.first);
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

  /// 在同一事务内创建习惯并写入目标历史。
  ///
  /// 供新建习惯使用，避免习惯记录与目标历史分两次提交。
  Future<void> insertHabitWithTargetHistories(
    Habit habit,
    List<HabitTargetHistory> histories,
  ) async {
    await db.transaction((txn) async {
      await txn.insert('habits', _habitToRow(habit),
          conflictAlgorithm: ConflictAlgorithm.ignore);
      for (final history in histories) {
        final rows = await txn.query(
          'habit_target_history',
          where: 'habit_id = ? AND effective_date = ?',
          whereArgs: [history.habitId, history.effectiveDate],
          limit: 1,
        );
        if (rows.isEmpty) {
          await txn.insert('habit_target_history', {
            'habit_id': history.habitId,
            'daily_target_count': history.dailyTargetCount,
            'effective_date': history.effectiveDate,
            'created_at': history.createdAtMs,
          });
        } else {
          await txn.update(
            'habit_target_history',
            {
              'daily_target_count': history.dailyTargetCount,
              'created_at': history.createdAtMs,
            },
            where: 'habit_id = ? AND effective_date = ?',
            whereArgs: [history.habitId, history.effectiveDate],
          );
        }
      }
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

  /// 在同一数据库事务内更新习惯字段并写入目标历史。
  ///
  /// 用于编辑页保存：基本字段与目标历史要么全部提交，要么全部回滚。
  /// `applyDailyTargetToCache` 为 true 时，同时更新 `daily_target_count` 缓存。
  Future<Habit?> updateHabitAndDailyTarget(
    Habit habit, {
    HabitTargetHistory? targetHistory,
    bool applyDailyTargetToCache = false,
  }) async {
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
        dailyTargetCount: applyDailyTargetToCache && targetHistory != null
            ? targetHistory.dailyTargetCount
            : habit.dailyTargetCount,
      );
      await txn.update('habits', _habitToRow(next),
          where: 'id = ?', whereArgs: [habit.id]);

      if (targetHistory != null) {
        final historyRows = await txn.query(
          'habit_target_history',
          where: 'habit_id = ? AND effective_date = ?',
          whereArgs: [targetHistory.habitId, targetHistory.effectiveDate],
          limit: 1,
        );
        if (historyRows.isEmpty) {
          await txn.insert('habit_target_history', {
            'habit_id': targetHistory.habitId,
            'daily_target_count': targetHistory.dailyTargetCount,
            'effective_date': targetHistory.effectiveDate,
            'created_at': targetHistory.createdAtMs,
          });
        } else {
          await txn.update(
            'habit_target_history',
            {
              'daily_target_count': targetHistory.dailyTargetCount,
              'created_at': targetHistory.createdAtMs,
            },
            where: 'habit_id = ? AND effective_date = ?',
            whereArgs: [targetHistory.habitId, targetHistory.effectiveDate],
          );
        }
      }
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

  /// 恢复软删除：清除 deleted_at，保留其余数据。
  Future<Habit?> restoreHabit(String id) async {
    return db.transaction((txn) async {
      final rows = await txn.query('habits',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _habitFromRow(rows.first);
      if (!old.deleted) return old;
      final now = DateTime.now().millisecondsSinceEpoch;
      final next = old.copyWith(
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
        clearDeletedAt: true,
      );
      await txn.update('habits', _habitToRow(next),
          where: 'id = ?', whereArgs: [id]);
      return next;
    });
  }

  /// 永久删除：移除习惯及其打卡记录与目标历史。
  Future<void> permanentlyDeleteHabit(String id) async {
    await db.transaction((txn) async {
      await txn.delete('check_ins',
          where: 'habit_id = ?', whereArgs: [id]);
      await txn.delete('habit_target_history',
          where: 'habit_id = ?', whereArgs: [id]);
      await txn.delete('habits', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// 打卡：无行→插入；有效行→幂等返回；tombstone 行→复活并更新 completed_at。
  /// `created_at` 与 `note` 始终保留；`rev` 在复活时 +1。
  Future<CheckInResult> checkIn(String habitId, String date) async {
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
          completedAtMs: now,
          updatedAtMs: now,
        );
        await txn.insert('check_ins', _checkInToRow(created));
        return CheckInResult(
          checkIn: created,
          alreadyChecked: false,
          revived: false,
        );
      }
      final old = _checkInFromRow(rows.first);
      if (!old.deleted) {
        return CheckInResult(
          checkIn: old,
          alreadyChecked: true,
          revived: false,
        );
      }
      final next = old.copyWith(
        clearDeletedAt: true,
        completedAtMs: now,
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
      );
      await txn.update('check_ins', _checkInToRow(next),
          where: 'id = ?', whereArgs: [old.id]);
      return CheckInResult(
        checkIn: next,
        alreadyChecked: false,
        revived: true,
      );
    });
  }

  /// 插入一条新的独立打卡记录（不检查唯一约束）。
  Future<void> insertCheckIn(CheckIn checkIn) async {
    await db.insert('check_ins', _checkInToRow(checkIn),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Upsert 目标历史记录：同一天多次修改时更新已有记录。
  Future<void> upsertTargetHistory(HabitTargetHistory history) async {
    await db.transaction((txn) async {
      final rows = await txn.query(
        'habit_target_history',
        where: 'habit_id = ? AND effective_date = ?',
        whereArgs: [history.habitId, history.effectiveDate],
        limit: 1,
      );
      if (rows.isEmpty) {
        await txn.insert('habit_target_history', {
          'habit_id': history.habitId,
          'daily_target_count': history.dailyTargetCount,
          'effective_date': history.effectiveDate,
          'created_at': history.createdAtMs,
        });
      } else {
        await txn.update(
          'habit_target_history',
          {
            'daily_target_count': history.dailyTargetCount,
            'created_at': history.createdAtMs,
          },
          where: 'habit_id = ? AND effective_date = ?',
          whereArgs: [history.habitId, history.effectiveDate],
        );
      }
    });
  }

  /// 按 ID 撤销一条打卡记录。
  Future<CheckIn?> undoCheckInById(String id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final rows = await txn.query('check_ins',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _checkInFromRow(rows.first);
      if (old.deleted) return old;
      final next = old.copyWith(
        deletedAtMs: now,
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
      );
      await txn.update('check_ins', _checkInToRow(next),
          where: 'id = ?', whereArgs: [id]);
      return next;
    });
  }

  /// 批量撤销多条打卡记录。
  Future<void> undoCheckIns(List<String> ids) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      for (final id in ids) {
        final rows = await txn.query('check_ins',
            where: 'id = ? AND deleted_at IS NULL',
            whereArgs: [id],
            limit: 1);
        if (rows.isEmpty) continue;
        final old = _checkInFromRow(rows.first);
        final next = old.copyWith(
          deletedAtMs: now,
          rev: old.rev + 1,
          dirty: true,
          updatedAtMs: now,
        );
        await txn.update('check_ins', _checkInToRow(next),
            where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  /// 更新打卡日志：只改 note/rev/dirty/updated_at，不改 completed_at 与 created_at。
  Future<CheckIn?> updateCheckInNote(String id, String note) async {
    if (note.length > 500) {
      throw const FormatException('打卡日志不能超过 500 个字符');
    }
    return db.transaction((txn) async {
      final rows = await txn.query('check_ins',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _checkInFromRow(rows.first);
      final now = DateTime.now().millisecondsSinceEpoch;
      final next = old.copyWith(
        note: note,
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
      );
      await txn.update('check_ins', _checkInToRow(next),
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
          completedAtMs: now,
          updatedAtMs: now,
        );
        await txn.insert('check_ins', _checkInToRow(created));
        return created;
      }
      final old = _checkInFromRow(rows.first);
      final next = old.deleted
          ? old.copyWith(
              clearDeletedAt: true,
              completedAtMs: now,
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
  /// 保留 created_at、completed_at 与 note。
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

  /// 分类：新增（名称 trim 后 1–20 字，有效分类内大小写不敏感唯一）。
  Future<void> insertCategory(Category category) async {
    final name = _validateCategoryName(category.name);
    await db.transaction((txn) async {
      await _ensureCategoryNameUnique(txn, name);
      await txn.insert(
        'categories',
        _categoryToRow(category.copyWith(name: name)),
      );
    });
  }

  /// 分类：改名（唯一校验；rev+1、dirty=1、updated_at=now）。
  Future<Category?> updateCategory(Category category) async {
    final name = _validateCategoryName(category.name);
    return db.transaction((txn) async {
      final rows = await txn.query('categories',
          where: 'id = ?', whereArgs: [category.id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _categoryFromRow(rows.first);
      if (old.deleted) return null;
      await _ensureCategoryNameUnique(txn, name, excludeId: category.id);
      final now = DateTime.now().millisecondsSinceEpoch;
      final next = old.copyWith(
        name: name,
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
      );
      await txn.update('categories', _categoryToRow(next),
          where: 'id = ?', whereArgs: [category.id]);
      return next;
    });
  }

  /// 删除分类（单事务）：先清空所有引用该分类的习惯（含归档/软删除），
  /// 再对分类置软删除 tombstone。
  Future<Category?> deleteCategory(String id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final rows = await txn.query('categories',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return null;
      final old = _categoryFromRow(rows.first);
      if (old.deleted) return old;
      await txn.rawUpdate(
        'UPDATE habits SET category_id = NULL, rev = rev + 1, '
        'dirty = 1, updated_at = ? WHERE category_id = ?',
        [now, id],
      );
      final next = old.copyWith(
        rev: old.rev + 1,
        dirty: true,
        updatedAtMs: now,
        deletedAtMs: now,
      );
      await txn.update('categories', _categoryToRow(next),
          where: 'id = ?', whereArgs: [id]);
      return next;
    });
  }

  /// 分类排序（单事务）：按给定 id 顺序写 sort_order=i，仅更新有效分类。
  Future<void> reorderCategories(List<String> orderedIds) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.rawUpdate(
          'UPDATE categories SET sort_order = ?, rev = rev + 1, '
          'dirty = 1, updated_at = ? WHERE id = ? AND deleted_at IS NULL',
          [i, now, orderedIds[i]],
        );
      }
    });
  }

  /// 整库替换（仅用于 restoreFromBackup）：单事务内清空三张业务表后按
  /// categories → habits → check_ins 顺序导入。失败自动回滚。
  Future<void> replaceAll({
    required List<Habit> habits,
    required List<CheckIn> checkIns,
    required List<Category> categories,
    List<HabitTargetHistory> targetHistories = const [],
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete('check_ins');
      await txn.delete('habits');
      await txn.delete('categories');
      await txn.delete('habit_target_history');
      for (final category in categories) {
        final created =
            category.createdAtMs == 0 ? now : category.createdAtMs;
        final row = _categoryToRow(category.copyWith(
          name: category.name.trim(),
          rev: category.rev < 1 ? 1 : category.rev,
          dirty: true,
          createdAtMs: created,
          updatedAtMs: category.updatedAtMs == 0 ? now : category.updatedAtMs,
        ));
        await txn.insert('categories', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final habit in habits) {
        final row = _habitToRow(habit.copyWith(
          rev: habit.rev < 1 ? 1 : habit.rev,
          dirty: true,
          updatedAtMs: habit.updatedAtMs == 0 ? now : habit.updatedAtMs,
          createdAtMs: habit.createdAtMs == 0 ? now : habit.createdAtMs,
        ));
        await txn.insert('habits', row,
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final h in targetHistories) {
        await txn.insert(
          'habit_target_history',
          {
            'habit_id': h.habitId,
            'daily_target_count': h.dailyTargetCount,
            'effective_date': h.effectiveDate,
            'created_at': h.createdAtMs > 0 ? h.createdAtMs : now,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final c in checkIns) {
        final effectiveCreatedAt = c.createdAtMs > 0 ? c.createdAtMs : now;
        final effectiveCompletedAt =
            c.completedAtMs > 0 ? c.completedAtMs : effectiveCreatedAt;
        final completedAt = effectiveCompletedAt > effectiveCreatedAt
            ? effectiveCompletedAt
            : effectiveCreatedAt;
        await txn.insert(
          'check_ins',
          _checkInToRow(c.copyWith(
            rev: c.rev < 1 ? 1 : c.rev,
            dirty: true,
            updatedAtMs: c.updatedAtMs == 0 ? now : c.updatedAtMs,
            createdAtMs: effectiveCreatedAt,
            completedAtMs: completedAt,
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

  /// 本机声音开关：缺失视为开启；仅显式 '0' 视为关闭。
  Future<bool> getSoundEnabled() async {
    final value = await getMeta('sound_enabled');
    if (value == null) return true;
    return value == '1';
  }

  /// 一次性将旧版默认关闭调整为默认开启。
  ///
  /// 仅在尚未初始化时执行：已有用户主动设置 ('0'/'1') 时保留；
  /// 缺失或旧默认 '0' 统一置为 '1'。初始化标记写入后不再重复覆盖。
  Future<void> ensureSoundEnabledDefault() async {
    final initialized = await getMeta('sound_enabled_default_initialized');
    if (initialized == '1') return;
    final current = await getMeta('sound_enabled');
    if (current == null || current == '0') {
      await setMeta('sound_enabled', '1');
    }
    await setMeta('sound_enabled_default_initialized', '1');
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
    int? completedAtMs,
    int? updatedAtMs,
    int? rev,
    bool? dirty,
    int? deletedAtMs,
    bool clearDeletedAt = false,
    String? note,
    int? quantity,
  }) {
    return CheckIn(
      id: id,
      habitId: habitId,
      dateKey: dateKey,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      completedAtMs: completedAtMs ?? this.completedAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rev: rev ?? this.rev,
      dirty: dirty ?? this.dirty,
      deletedAtMs: clearDeletedAt ? null : (deletedAtMs ?? this.deletedAtMs),
      note: note ?? this.note,
      quantity: quantity ?? this.quantity,
    );
  }
}
