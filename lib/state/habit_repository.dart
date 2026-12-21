import 'dart:async';

import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../db/backup_codec.dart';
import '../db/habit_dao.dart';
import '../db/migrator.dart';
import '../models/habit.dart';
import '../storage/legacy_prefs.dart';
import '../utils/date_utils.dart';

/// 应用状态与仓储层。
///
/// - 写入：所有修改通过 `_mutate` 串行队列进入 DAO 事务，随后刷新内存缓存并通知 UI。
/// - 读取：活跃习惯与打卡记录缓存在内存，统计方法保持同步签名，UI 无需异步等待。
/// - 备份：`exportBackup` / `restoreFromBackup` 为整库备份恢复；
///   `mergeFromRemote` 仅为未来同步预留，本阶段不实现。
class HabitRepository extends ChangeNotifier {
  HabitRepository(this._db, {LegacyPrefs? legacy})
      : _dao = HabitDao(_db.db),
        _legacy = legacy ?? LegacyPrefs();

  final AppDatabase _db;
  final HabitDao _dao;
  final LegacyPrefs _legacy;

  /// 全量习惯（含已删除 tombstone 记录）。
  final List<Habit> _habits = [];

  /// 仅有效打卡：habitId 到日期集合（dateKey）的映射。
  final Map<String, Set<String>> _checkIns = {};

  bool _loaded = false;
  Future<void> _queue = Future.value();
  String? _legacyMigrationError;

  bool get loaded => _loaded;

  /// 旧版数据迁移失败原因；null 表示未失败。
  /// 失败时旧数据仍保留在 SharedPreferences，但尚未迁入当前数据库。
  String? get legacyMigrationError => _legacyMigrationError;

  /// 活跃习惯（未删除、未归档）。
  List<Habit> get activeHabits {
    final list = _habits
        .where((h) => !h.deleted && !h.archived)
        .toList()
      ..sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
    return list;
  }

  List<Habit> get archivedHabits =>
      _habits.where((h) => !h.deleted && h.archived).toList();

  /// 打开数据库后的首次加载：先做一次性迁移，再读取数据。
  Future<void> load() async {
    final migrationError = await Migrator.run(
      db: _db.db,
      legacy: _legacy,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    _legacyMigrationError = migrationError == null
        ? null
        : '旧数据仍保留，但尚未迁入当前数据库：$migrationError';
    await _dao.ensureDeviceId();
    await _reload();
    _loaded = true;
    notifyListeners();
  }

  Future<void> _reload() async {
    final habits = await _dao.loadHabits();
    _habits
      ..clear()
      ..addAll(habits);
    final checkIns = await _dao.loadCheckIns();
    _checkIns.clear();
    for (final c in checkIns) {
      if (!c.deleted) {
        _checkIns.putIfAbsent(c.habitId, () => <String>{}).add(c.dateKey);
      }
    }
  }

  /// 串行化所有写操作，避免事务交错；异常记录后继续后续队列。
  Future<T> _mutate<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (e, st) {
        debugPrint('数据写入失败: $e\n$st');
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> flush() => _queue;

  // ---------------------------------------------------------------------------
  // 备份导出 / 恢复（整库替换）
  // ---------------------------------------------------------------------------

  /// 从 SQLite 查询组装 v2 备份信封（含 tombstone）。
  Future<String> exportBackup() => _mutate(() => BackupCodec.export(_dao));

  /// 只读预检备份文本：校验格式并返回摘要，不修改数据库与缓存。
  ({int version, int habitCount, int checkInCount, bool isEmpty})
      previewBackup(String raw, {int? nowMs}) {
    final parsed = BackupCodec.parse(
      raw,
      nowMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    return (
      version: parsed.version,
      habitCount: parsed.habits.length,
      checkInCount: parsed.checkIns.length,
      isEmpty: parsed.habits.isEmpty && parsed.checkIns.isEmpty,
    );
  }

  /// 备份恢复：整库覆盖。
  ///
  /// 仅在用户主动“导入备份/换机恢复”时使用。导入后全部记录 `dirty=1`
  /// （等同本地最新变更，待未来同步）。与 `mergeFromRemote` 严格分离。
  /// 默认拒绝合法但完全为空的备份；只有 [allowEmpty] 为 true 才允许清空。
  Future<void> restoreFromBackup(String raw, {bool allowEmpty = false}) async {
    await _mutate(() async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final parsed = BackupCodec.parse(raw, nowMs: nowMs);
      if (!allowEmpty && parsed.habits.isEmpty && parsed.checkIns.isEmpty) {
        throw const FormatException('备份为空，不包含任何习惯或打卡记录');
      }
      await _dao.replaceAll(
        habits: parsed.habits
            .map((h) => h.copyWith(dirty: true))
            .toList(),
        checkIns: parsed.checkIns
            .map((c) => c.copyWith(dirty: true))
            .toList(),
      );
      await _reload();
    });
    notifyListeners();
  }

  /// 未来同步引擎入口：按记录合并远端变更（tombstone 保留，按 rev/updatedAt 判定）。
  /// 本阶段不实现，避免提前引入未验证的同步逻辑。
  Future<void> mergeFromRemote(String raw) {
    throw UnimplementedError('mergeFromRemote 属于未来同步阶段，本阶段未启用');
  }

  // ---------------------------------------------------------------------------
  // 习惯 CRUD
  // ---------------------------------------------------------------------------

  Future<Habit> addHabit({
    required String name,
    required IconData icon,
    required Color color,
    required List<int> weekdays,
    String reminder = '',
    String note = '',
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final habit = Habit(
      id: newUuid(),
      name: name,
      iconCodePoint: icon.codePoint,
      colorValue: color.toARGB32(),
      weekdays: weekdays.toSet().toList()..sort(),
      reminder: reminder,
      note: note,
      createdAtMs: now,
      updatedAtMs: now,
    );
    await _mutate(() async {
      await _dao.insertHabit(habit);
      _habits.add(habit);
    });
    notifyListeners();
    return habit;
  }

  Future<void> updateHabit(Habit updated) async {
    await _mutate(() async {
      final saved = await _dao.updateHabit(updated);
      if (saved == null) return;
      final index = _habits.indexWhere((h) => h.id == updated.id);
      if (index >= 0) _habits[index] = saved;
    });
    notifyListeners();
  }

  Future<void> archiveHabit(String id, {bool archived = true}) async {
    await _mutate(() async {
      final saved = await _dao.setArchived(id, archived);
      if (saved == null) return;
      final index = _habits.indexWhere((h) => h.id == id);
      if (index >= 0) _habits[index] = saved;
    });
    notifyListeners();
  }

  Future<void> deleteHabit(String id) async {
    await _mutate(() async {
      final saved = await _dao.softDeleteHabit(id);
      if (saved == null) return;
      final index = _habits.indexWhere((h) => h.id == id);
      if (index >= 0) _habits[index] = saved;
    });
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 打卡
  // ---------------------------------------------------------------------------

  bool isChecked(Habit habit, DateTime day) =>
      _checkIns[habit.id]?.contains(dateKey(day)) ?? false;

  Future<void> toggleCheckIn(Habit habit, DateTime day) async {
    final key = dateKey(day);
    await _mutate(() async {
      final result = await _dao.toggleCheckIn(habit.id, key);
      if (result == null) return;
      final set = _checkIns.putIfAbsent(habit.id, () => <String>{});
      if (result.deleted) {
        set.remove(key);
      } else {
        set.add(key);
      }
    });
    notifyListeners();
  }

  Future<void> undoCheckIn(Habit habit, DateTime day) async {
    final key = dateKey(day);
    await _mutate(() async {
      final result = await _dao.undoCheckIn(habit.id, key);
      if (result == null) return;
      _checkIns[habit.id]?.remove(key);
    });
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 统计（基于内存缓存，同步计算）
  // ---------------------------------------------------------------------------

  /// 到 [today] 为止的连续打卡天数（只统计应打卡日：按 weekdays 过滤）。
  /// 空或含非法 weekdays 时安全返回 0；合法 weekdays 以最早打卡日期为下界，
  /// 不限制天数上限，并保留创建日前补卡计入连续天数的行为。
  int currentStreak(Habit habit, DateTime today) {
    final weekdays = habit.weekdays;
    if (weekdays.isEmpty || weekdays.any((d) => d < 1 || d > 7)) return 0;
    final checkedDays = _checkIns[habit.id];
    if (checkedDays == null || checkedDays.isEmpty) return 0;
    DateTime? earliest;
    for (final key in checkedDays) {
      try {
        final day = parseDateKey(key);
        if (earliest == null || day.isBefore(earliest)) earliest = day;
      } catch (_) {
        continue;
      }
    }
    if (earliest == null) return 0;

    final todayOnly = dateOnly(today);
    var cursor = todayOnly;
    // 今天若尚未打卡，不打断昨天以前的连续记录。
    if (!isChecked(habit, cursor)) {
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    var streak = 0;
    while (!cursor.isBefore(earliest)) {
      if (!habit.isScheduledOn(cursor)) {
        cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
        continue;
      }
      if (isChecked(habit, cursor)) {
        streak++;
        cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
      } else {
        break;
      }
    }
    return streak;
  }

  int longestStreak(Habit habit, DateTime today) {
    final todayOnly = dateOnly(today);
    final start = habit.createdAtMs > 0
        ? dateOnly(DateTime.fromMillisecondsSinceEpoch(habit.createdAtMs))
        : todayOnly;
    var best = 0;
    var run = 0;
    var cursor = start;
    while (!cursor.isAfter(todayOnly)) {
      if (habit.isScheduledOn(cursor)) {
        if (isChecked(habit, cursor)) {
          run++;
          if (run > best) best = run;
        } else {
          run = 0;
        }
      }
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
    return best;
  }

  /// 某天应打卡的习惯数 / 已打卡数。
  int scheduledCountOn(DateTime day) =>
      activeHabits.where((h) => h.isScheduledOn(day)).length;

  int doneCountOn(DateTime day) =>
      activeHabits.where((h) => h.isScheduledOn(day) && isChecked(h, day)).length;

  /// 某月总应打卡次数与完成次数（用于月历与完成率）。
  ({int scheduled, int done}) monthSummary(DateTime month, DateTime today) {
    var scheduled = 0;
    var done = 0;
    for (final day in daysOfMonth(month)) {
      if (day.isAfter(dateOnly(today))) break;
      for (final habit in activeHabits) {
        if (habit.isScheduledOn(day)) {
          scheduled++;
          if (isChecked(habit, day)) done++;
        }
      }
    }
    return (scheduled: scheduled, done: done);
  }

  /// 过去 [days] 天内每日完成率（没有应打卡的日子返回 null）。
  List<double?> completionTrend(DateTime today, {int days = 14}) {
    final result = <double?>[];
    final todayOnly = dateOnly(today);
    for (var i = days - 1; i >= 0; i--) {
      final day = DateTime(todayOnly.year, todayOnly.month, todayOnly.day - i);
      final scheduled = scheduledCountOn(day);
      result.add(scheduled == 0 ? null : doneCountOn(day) / scheduled);
    }
    return result;
  }
}
