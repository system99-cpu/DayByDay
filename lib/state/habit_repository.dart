import 'dart:async';

import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../db/backup_codec.dart';
import '../db/habit_dao.dart';
import '../db/migrator.dart';
import '../models/category.dart';
import '../models/habit.dart';
import '../services/sound_service.dart';
import '../storage/legacy_prefs.dart';
import '../utils/date_utils.dart';

/// 历史记录条目：一条有效打卡及其所属习惯（含已归档习惯）。
class CheckInRecord {
  const CheckInRecord({required this.habit, required this.checkIn});

  final Habit habit;
  final CheckIn checkIn;

  String get id => checkIn.id;
  String get habitId => checkIn.habitId;
  String get dateKey => checkIn.dateKey;
  String get note => checkIn.note;
  int get completedAtMs => checkIn.completedAtMs;
  bool get archived => habit.archived;
}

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

  /// 有效打卡日期集合：habitId -> {dateKey}。
  final Map<String, Set<String>> _activeDays = {};

  /// 仅有效打卡的日志：habitId -> dateKey -> note（取当天最新记录）。
  final Map<String, Map<String, String>> _notes = {};

  /// 仅有效打卡的完整记录：habitId -> dateKey -> `List<CheckIn>`。
  final Map<String, Map<String, List<CheckIn>>> _activeCheckIns = {};

  /// 目标次数历史：habitId -> `List<HabitTargetHistory>`。
  final Map<String, List<HabitTargetHistory>> _targetHistory = {};

  /// 全量分类（含 tombstone）。
  final List<Category> _categories = [];

  /// 本机声音开关（默认开启）。
  bool _soundEnabled = true;

  /// 本机打卡成功提示音标识（设备级设置，不进入备份）。
  String _checkInSoundId = kDefaultCheckInSoundId;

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

  List<Habit> get deletedHabits =>
      _habits.where((h) => h.deleted).toList()
        ..sort((a, b) => (a.deletedAtMs ?? 0).compareTo(b.deletedAtMs ?? 0));

  /// 所有未软删除习惯（含已归档），用于历史记录。
  List<Habit> get visibleHabits {
    final list = _habits.where((h) => !h.deleted).toList()
      ..sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
    return list;
  }

  /// 某分类下的习惯数：包含已归档，不包含已软删除。
  int habitCountInCategory(String categoryId) => _habits
      .where((h) => !h.deleted && h.categoryId == categoryId)
      .length;

  /// 有效分类，按 sort_order、created_at、id 稳定排序。
  List<Category> get activeCategories {
    final list = _categories.where((c) => !c.deleted).toList()
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        if (byOrder != 0) return byOrder;
        final byCreated = a.createdAtMs.compareTo(b.createdAtMs);
        if (byCreated != 0) return byCreated;
        return a.id.compareTo(b.id);
      });
    return list;
  }

  /// 全部分类（含 tombstone，备份用）。
  List<Category> get allCategories => List.unmodifiable(_categories);

  /// 本机打卡音效开关；meta 缺失或非 '1' 均为关闭。
  bool get soundEnabled => _soundEnabled;

  /// 本机打卡成功提示音标识。
  String get checkInSoundId => _checkInSoundId;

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
    await _dao.ensureSoundEnabledDefault();
    _soundEnabled = await _dao.getSoundEnabled();
    _checkInSoundId =
        checkInSoundOptionById(await _dao.getMeta('check_in_sound')).id;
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
    _activeDays.clear();
    _notes.clear();
    _activeCheckIns.clear();
    for (final c in checkIns) {
      if (!c.deleted) {
        _activeDays.putIfAbsent(c.habitId, () => <String>{}).add(c.dateKey);
        final list = _activeCheckIns
            .putIfAbsent(c.habitId, () => <String, List<CheckIn>>{})
            .putIfAbsent(c.dateKey, () => <CheckIn>[]);
        list.add(c);
        // 取完成时间最晚的记录作为当天主日志。
        list.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
        _notes.putIfAbsent(c.habitId, () => <String, String>{})[c.dateKey] =
            list.last.note;
      }
    }
    final histories = await _dao.loadTargetHistory();
    _targetHistory.clear();
    for (final h in histories) {
      _targetHistory.putIfAbsent(h.habitId, () => <HabitTargetHistory>[]).add(h);
    }
    // 根据当前日期刷新 daily_target_count 缓存。
    final todayKey = dateKey(DateTime.now());
    for (var i = 0; i < _habits.length; i++) {
      final h = _habits[i];
      final t = targetForById(h.id, todayKey, fallback: h.dailyTargetCount);
      if (t != h.dailyTargetCount) {
        final saved = await _dao.updateHabit(h.copyWith(dailyTargetCount: t));
        _habits[i] = saved ?? h.copyWith(dailyTargetCount: t);
      }
    }
    final categories = await _dao.loadCategories();
    _categories
      ..clear()
      ..addAll(categories);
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

  /// 从 SQLite 查询组装 v3 备份信封（含 tombstone）。
  Future<String> exportBackup() => _mutate(() => BackupCodec.export(_dao));

  /// 只读预检备份文本：校验格式并返回摘要，不修改数据库与缓存。
  ({int version, int habitCount, int checkInCount, int categoryCount, bool isEmpty})
      previewBackup(String raw, {int? nowMs}) {
    final parsed = BackupCodec.parse(
      raw,
      nowMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    return (
      version: parsed.version,
      habitCount: parsed.habits.length,
      checkInCount: parsed.checkIns.length,
      categoryCount: parsed.categories.length,
      isEmpty: parsed.habits.isEmpty &&
          parsed.checkIns.isEmpty &&
          parsed.categories.isEmpty,
    );
  }

  /// 备份恢复：整库覆盖。
  ///
  /// 仅在用户主动“导入备份/换机恢复”时使用。导入后全部记录 `dirty=1`
  /// （等同本地最新变更，待未来同步）。与 `mergeFromRemote` 严格分离。
  /// 默认拒绝三张业务表全部为空的备份；只有 [allowEmpty] 为 true 才允许清空。
  /// 保留本机 meta（device_id、sound_enabled、schema_version）。
  Future<void> restoreFromBackup(String raw, {bool allowEmpty = false}) async {
    await _mutate(() async {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final parsed = BackupCodec.parse(raw, nowMs: nowMs);
      final isEmpty = parsed.habits.isEmpty &&
          parsed.checkIns.isEmpty &&
          parsed.categories.isEmpty;
      if (!allowEmpty && isEmpty) {
        throw const FormatException('备份为空，不包含任何习惯、打卡记录或分类');
      }
      await _dao.replaceAll(
        habits: parsed.habits.map((h) => h.copyWith(dirty: true)).toList(),
        checkIns: parsed.checkIns
            .map((c) => c.copyWith(dirty: true))
            .toList(),
        categories: parsed.categories
            .map((c) => c.copyWith(dirty: true))
            .toList(),
        targetHistories: parsed.targetHistories,
        nowMs: nowMs,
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

  String? _validCategoryId(String? id) {
    if (id == null) return null;
    return activeCategories.any((c) => c.id == id) ? id : null;
  }

  Future<Habit> addHabit({
    required String name,
    required IconData icon,
    required Color color,
    required List<int> weekdays,
    String reminder = '',
    String note = '',
    String? categoryId,
    String scheduleType = 'weekdays',
    int? intervalDays,
    String? startDate,
    String? endDate,
    bool precheckEnabled = false,
    String precheckContent = '',
    bool postNoteEnabled = false,
    bool encouragementEnabled = false,
    String encouragementText = '',
    String reminderTimes = '[]',
    String? reminderSoundUri,
    String? reminderSoundName,
    String? timePeriod,
    int dailyTarget = 1,
    DateTime? targetEffectiveDate,
  }) async {
    if (dailyTarget < 1 || dailyTarget > 99) {
      throw const FormatException('每日目标次数需在 1–99 之间');
    }
    final effective = targetEffectiveDate ?? DateTime.now();
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final effOnly = DateTime(effective.year, effective.month, effective.day);
    if (effOnly.isBefore(todayOnly)) {
      throw const FormatException('不允许追溯修改过去日期的目标');
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final creationDay = DateTime.fromMillisecondsSinceEpoch(now);
    final creationKey = dateKey(creationDay);
    final habit = Habit(
      id: newUuid(),
      name: name.trim(),
      iconCodePoint: icon.codePoint,
      colorValue: color.toARGB32(),
      weekdays: weekdays.toSet().toList()..sort(),
      reminder: reminder,
      note: note,
      createdAtMs: now,
      updatedAtMs: now,
      categoryId: timePeriod != null ? null : _validCategoryId(categoryId),
      scheduleType: scheduleType,
      intervalDays: intervalDays,
      startDate: startDate,
      endDate: endDate,
      precheckEnabled: precheckEnabled,
      precheckContent: precheckContent,
      postNoteEnabled: postNoteEnabled,
      encouragementEnabled: encouragementEnabled,
      encouragementText: encouragementText,
      reminderTimes: reminderTimes,
      reminderSoundUri: reminderSoundUri,
      reminderSoundName: reminderSoundName,
      timePeriod: timePeriod,
      dailyTargetCount: effOnly.isAfter(todayOnly) ? 1 : dailyTarget,
    );
    final error = habit.validateForSave();
    if (error != null) throw FormatException(error);

    final histories = <HabitTargetHistory>[];
    // 新习惯的默认初始历史：创建日目标 1。
    if (dailyTarget == 1 && !effOnly.isAfter(todayOnly)) {
      histories.add(HabitTargetHistory(
        habitId: habit.id,
        dailyTargetCount: 1,
        effectiveDate: creationKey,
        createdAtMs: now,
      ));
    } else {
      // 当天生效的非默认目标直接覆盖创建日历史。
      if (!effOnly.isAfter(todayOnly)) {
        histories.add(HabitTargetHistory(
          habitId: habit.id,
          dailyTargetCount: dailyTarget,
          effectiveDate: creationKey,
          createdAtMs: now,
        ));
      } else {
        histories.add(HabitTargetHistory(
          habitId: habit.id,
          dailyTargetCount: 1,
          effectiveDate: creationKey,
          createdAtMs: now,
        ));
        histories.add(HabitTargetHistory(
          habitId: habit.id,
          dailyTargetCount: dailyTarget,
          effectiveDate: dateKey(effOnly),
          createdAtMs: now,
        ));
      }
    }

    await _mutate(() async {
      await _dao.insertHabitWithTargetHistories(habit, histories);
      final list = _targetHistory.putIfAbsent(
          habit.id, () => <HabitTargetHistory>[]);
      for (final history in histories) {
        list.removeWhere((h) => h.effectiveDate == history.effectiveDate);
        list.add(history);
      }
      _habits.add(habit);
    });
    notifyListeners();
    return habit;
  }

  Future<void> updateHabit(
    Habit updated, {
    int? dailyTarget,
    DateTime? targetEffectiveDate,
  }) async {
    final candidate = updated.copyWith(
      name: updated.name.trim(),
      categoryId: updated.timePeriod != null
          ? null
          : _validCategoryId(updated.categoryId),
    );
    final error = candidate.validateForSave();
    if (error != null) throw FormatException(error);

    if (dailyTarget != null) {
      if (dailyTarget < 1 || dailyTarget > 99) {
        throw const FormatException('每日目标次数需在 1–99 之间');
      }
      final effective = targetEffectiveDate ?? DateTime.now();
      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final effOnly = DateTime(effective.year, effective.month, effective.day);
      if (effOnly.isBefore(todayOnly)) {
        throw const FormatException('不允许追溯修改过去日期的目标');
      }
    }

    await _mutate(() async {
      Habit? saved;
      HabitTargetHistory? history;
      var applyDailyTargetToCache = false;
      if (dailyTarget != null) {
        final effective = targetEffectiveDate ?? DateTime.now();
        final today = DateTime.now();
        final todayOnly = DateTime(today.year, today.month, today.day);
        final effOnly = DateTime(effective.year, effective.month, effective.day);
        final key = dateKey(effOnly);
        history = HabitTargetHistory(
          habitId: candidate.id,
          dailyTargetCount: dailyTarget,
          effectiveDate: key,
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        applyDailyTargetToCache = !effOnly.isAfter(todayOnly);
        saved = await _dao.updateHabitAndDailyTarget(
          candidate,
          targetHistory: history,
          applyDailyTargetToCache: applyDailyTargetToCache,
        );
      } else {
        saved = await _dao.updateHabit(candidate);
      }
      if (saved == null) return;
      final index = _habits.indexWhere((h) => h.id == updated.id);
      if (index >= 0) _habits[index] = saved;

      if (history != null) {
        final list = _targetHistory.putIfAbsent(
            candidate.id, () => <HabitTargetHistory>[]);
        list.removeWhere((h) => h.effectiveDate == history!.effectiveDate);
        list.add(history);
      }
    });
    notifyListeners();
  }

  /// 设置每日目标次数。effectiveDate 默认当天；未来日期只写历史，不改当前缓存。
  Future<void> setDailyTarget(
    Habit habit,
    int target, {
    DateTime? effectiveDate,
  }) async {
    if (target < 1 || target > 99) {
      throw const FormatException('每日目标次数需在 1–99 之间');
    }
    final effective = effectiveDate ?? DateTime.now();
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final effOnly = DateTime(effective.year, effective.month, effective.day);
    if (effOnly.isBefore(todayOnly)) {
      throw const FormatException('不允许追溯修改过去日期的目标');
    }
    final key = dateKey(effOnly);
    await _mutate(() async {
      final history = HabitTargetHistory(
        habitId: habit.id,
        dailyTargetCount: target,
        effectiveDate: key,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await _dao.upsertTargetHistory(history);
      // 更新缓存列表
      final list = _targetHistory.putIfAbsent(
          habit.id, () => <HabitTargetHistory>[]);
      list.removeWhere((h) => h.effectiveDate == key);
      list.add(history);
      // 当天生效：更新 habits.daily_target_count 缓存
      if (!effOnly.isAfter(todayOnly)) {
        final index = _habits.indexWhere((h) => h.id == habit.id);
        if (index >= 0) {
          final saved = await _dao.updateHabit(
              _habits[index].copyWith(dailyTargetCount: target));
          if (saved != null) _habits[index] = saved;
        }
      }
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

  Future<void> restoreHabit(String id) async {
    await _mutate(() async {
      final saved = await _dao.restoreHabit(id);
      if (saved == null) {
        throw StateError('恢复失败：习惯不存在');
      }
      final index = _habits.indexWhere((h) => h.id == id);
      if (index >= 0) {
        _habits[index] = saved;
      } else {
        _habits.add(saved);
      }
    });
    notifyListeners();
  }

  Future<void> permanentlyDeleteHabit(String id) async {
    await _mutate(() async {
      await _dao.permanentlyDeleteHabit(id);
      _habits.removeWhere((h) => h.id == id);
      _activeDays.remove(id);
      _notes.remove(id);
      _activeCheckIns.remove(id);
      _targetHistory.remove(id);
    });
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 打卡
  // ---------------------------------------------------------------------------

  int targetFor(Habit habit, DateTime day) =>
      targetForById(habit.id, dateKey(day), fallback: habit.dailyTargetCount);

  int targetForById(String habitId, String dayKey, {int fallback = 1}) {
    final list = _targetHistory[habitId];
    if (list == null || list.isEmpty) return fallback;
    final candidates = list
        .where((h) => h.effectiveDate.compareTo(dayKey) <= 0)
        .toList()
      ..sort((a, b) => a.effectiveDate.compareTo(b.effectiveDate));
    if (candidates.isEmpty) return fallback;
    return candidates.last.dailyTargetCount;
  }

  int checkInCount(Habit habit, DateTime day) {
    final key = dateKey(day);
    final list = _activeCheckIns[habit.id]?[key];
    if (list == null) return 0;
    return list.fold<int>(0, (sum, c) => sum + c.quantity);
  }

  bool isChecked(Habit habit, DateTime day) {
    return checkInCount(habit, day) >= targetFor(habit, day);
  }

  /// 有效打卡的日志；无记录或已撤销返回 null。
  String? noteFor(Habit habit, DateTime day) =>
      _notes[habit.id]?[dateKey(day)];

  /// 某天的有效打卡记录；无记录或已撤销返回 null。
  /// 多记录时返回当天最新一条。
  CheckIn? checkInFor(Habit habit, DateTime day) {
    final list = _activeCheckIns[habit.id]?[dateKey(day)];
    if (list == null || list.isEmpty) return null;
    list.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
    return list.last;
  }

  /// 某天的所有有效打卡记录。
  List<CheckIn> checkInsForDay(Habit habit, DateTime day) {
    final list = _activeCheckIns[habit.id]?[dateKey(day)];
    if (list == null) return const [];
    return List<CheckIn>.from(list);
  }

  /// 单习惯历史：未软删除习惯的有效打卡（含已归档），日期倒序。
  List<CheckIn> checkInsForHabit(String habitId) {
    if (!_habits.any((h) => h.id == habitId && !h.deleted)) return const [];
    final map = _activeCheckIns[habitId];
    if (map == null || map.isEmpty) return const [];
    final result = <CheckIn>[];
    for (final list in map.values) {
      result.addAll(list);
    }
    result.sort((a, b) => b.dateKey.compareTo(a.dateKey));
    return result;
  }

  /// 全部历史：所有未软删除习惯（含已归档）的有效打卡。
  /// 日期倒序；同日按习惯创建时间升序。已软删除习惯不返回。
  List<CheckInRecord> allCheckInRecords() {
    final records = <CheckInRecord>[];
    for (final habit in _habits) {
      if (habit.deleted) continue;
      final map = _activeCheckIns[habit.id];
      if (map == null) continue;
      for (final list in map.values) {
        for (final checkIn in list) {
          records.add(CheckInRecord(habit: habit, checkIn: checkIn));
        }
      }
    }
    records.sort((a, b) {
      final byDate = b.checkIn.dateKey.compareTo(a.checkIn.dateKey);
      if (byDate != 0) return byDate;
      return a.habit.createdAtMs.compareTo(b.habit.createdAtMs);
    });
    return records;
  }

  /// 标准打卡：每次成功插入一条独立记录；达到目标后阻止继续增加。
  Future<CheckInResult> checkIn(Habit habit, DateTime day) async {
    final key = dateKey(day);
    final target = targetFor(habit, day);
    final current = checkInCount(habit, day);
    if (current >= target) {
      // 已达到目标：不插入新记录。
      final existing = checkInFor(habit, day);
      return CheckInResult(
        checkIn: existing ??
            CheckIn(
              id: '',
              habitId: habit.id,
              dateKey: key,
              createdAtMs: 0,
              updatedAtMs: 0,
            ),
        alreadyChecked: true,
        revived: false,
      );
    }
    late CheckInResult result;
    await _mutate(() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      // 优先复活当天的 tombstone 记录，保留 note/created_at。
      final all = await _dao.findCheckInsByHabitDate(habit.id, key);
      final tombstones = all.where((c) => c.deleted).toList()
        ..sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
      if (tombstones.isNotEmpty) {
        final old = tombstones.last;
        final revived = old.copyWith(
          clearDeletedAt: true,
          completedAtMs: now,
          rev: old.rev + 1,
          dirty: true,
          updatedAtMs: now,
        );
        await _dao.insertCheckIn(revived);
        // We'll instead call update via insert with replace already wrote? Need fix.
        _activeDays.putIfAbsent(habit.id, () => <String>{}).add(key);
        final list = _activeCheckIns
            .putIfAbsent(habit.id, () => <String, List<CheckIn>>{})
            .putIfAbsent(key, () => <CheckIn>[]);
        list.removeWhere((c) => c.id == revived.id);
        list.add(revived);
        list.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
        _notes.putIfAbsent(habit.id, () => <String, String>{})[key] =
            list.last.note;
        result = CheckInResult(
          checkIn: revived,
          alreadyChecked: false,
          revived: true,
        );
        return;
      }
      final created = CheckIn(
        id: newUuid(),
        habitId: habit.id,
        dateKey: key,
        createdAtMs: now,
        completedAtMs: now,
        updatedAtMs: now,
        quantity: 1,
      );
      await _dao.insertCheckIn(created);
      _activeDays.putIfAbsent(habit.id, () => <String>{}).add(key);
      final list = _activeCheckIns
          .putIfAbsent(habit.id, () => <String, List<CheckIn>>{})
          .putIfAbsent(key, () => <CheckIn>[]);
      list.add(created);
      list.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
      _notes.putIfAbsent(habit.id, () => <String, String>{})[key] =
          list.last.note;
      result = CheckInResult(
        checkIn: created,
        alreadyChecked: false,
        revived: false,
      );
    });
    notifyListeners();
    return result;
  }

  Future<void> toggleCheckIn(Habit habit, DateTime day) async {
    final key = dateKey(day);
    await _mutate(() async {
      final result = await _dao.toggleCheckIn(habit.id, key);
      if (result == null) return;
      final set = _activeDays.putIfAbsent(habit.id, () => <String>{});
      if (result.deleted) {
        set.remove(key);
        _notes[habit.id]?.remove(key);
        _activeCheckIns[habit.id]?.remove(key);
      } else {
        set.add(key);
        _notes.putIfAbsent(habit.id, () => <String, String>{})[key] =
            result.note;
        _activeCheckIns.putIfAbsent(
          habit.id,
          () => <String, List<CheckIn>>{},
        ).putIfAbsent(key, () => <CheckIn>[]).add(result);
      }
    });
    notifyListeners();
  }

  Future<void> undoCheckIn(Habit habit, DateTime day) async {
    final key = dateKey(day);
    final list = _activeCheckIns[habit.id]?[key];
    if (list == null || list.isEmpty) return;
    list.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
    final latest = list.last;
    await undoCheckInById(habit, latest.id);
  }

  Future<void> undoCheckInById(Habit habit, String checkInId) async {
    await _mutate(() async {
      final saved = await _dao.undoCheckInById(checkInId);
      if (saved == null) return;
      // 从缓存移除该记录
      for (final entry in _activeCheckIns[habit.id]?.entries ?? <MapEntry<String, List<CheckIn>>>[]) {
        entry.value.removeWhere((c) => c.id == checkInId);
        if (entry.value.isEmpty) {
          _activeDays[habit.id]?.remove(entry.key);
          _notes[habit.id]?.remove(entry.key);
        } else {
          entry.value.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
          _notes[habit.id]?[entry.key] = entry.value.last.note;
        }
      }
    });
    notifyListeners();
  }

  Future<void> undoCheckIns(Habit habit, List<String> ids) async {
    await _mutate(() async {
      await _dao.undoCheckIns(ids);
      final idSet = ids.toSet();
      for (final entry in _activeCheckIns[habit.id]?.entries ?? <MapEntry<String, List<CheckIn>>>[]) {
        entry.value.removeWhere((c) => idSet.contains(c.id));
        if (entry.value.isEmpty) {
          _activeDays[habit.id]?.remove(entry.key);
          _notes[habit.id]?.remove(entry.key);
        } else {
          entry.value.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
          _notes[habit.id]?[entry.key] = entry.value.last.note;
        }
      }
    });
    notifyListeners();
  }

  /// 更新打卡日志（≤500 字）；不改 completed_at。
  Future<CheckIn?> updateCheckInNote(
    Habit habit,
    DateTime day,
    String note,
  ) async {
    final record = checkInFor(habit, day);
    if (record == null) return null;
    return updateCheckInNoteById(record.id, note, habit: habit, day: day);
  }

  Future<CheckIn?> updateCheckInNoteById(
    String id,
    String note, {
    Habit? habit,
    DateTime? day,
  }) async {
    CheckIn? saved;
    await _mutate(() async {
      saved = await _dao.updateCheckInNote(id, note);
      if (saved != null && habit != null && day != null) {
        final key = dateKey(day);
        final list = _activeCheckIns[habit.id]?[key];
        if (list != null) {
          final idx = list.indexWhere((c) => c.id == id);
          if (idx >= 0) list[idx] = saved!;
          list.sort((a, b) => a.completedAtMs.compareTo(b.completedAtMs));
          _notes.putIfAbsent(habit.id, () => <String, String>{})[key] =
              list.last.note;
        }
      }
    });
    if (saved != null) notifyListeners();
    return saved;
  }

  // ---------------------------------------------------------------------------
  // 分类
  // ---------------------------------------------------------------------------

  Future<Category> addCategory(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final maxOrder = activeCategories.fold<int>(
      -1,
      (max, c) => c.sortOrder > max ? c.sortOrder : max,
    );
    final category = Category(
      id: newUuid(),
      name: name.trim(),
      sortOrder: maxOrder + 1,
      createdAtMs: now,
      updatedAtMs: now,
    );
    await _mutate(() async {
      await _dao.insertCategory(category);
      _categories.add(category);
    });
    notifyListeners();
    return category;
  }

  Future<void> renameCategory(String id, String name) async {
    final index = _categories.indexWhere((c) => c.id == id);
    if (index < 0) return;
    await _mutate(() async {
      final saved =
          await _dao.updateCategory(_categories[index].copyWith(name: name));
      if (saved == null) return;
      _categories[index] = saved;
    });
    notifyListeners();
  }

  Future<void> deleteCategory(String id) async {
    await _mutate(() async {
      final saved = await _dao.deleteCategory(id);
      if (saved == null) return;
      final index = _categories.indexWhere((c) => c.id == id);
      if (index >= 0) _categories[index] = saved;
      for (var i = 0; i < _habits.length; i++) {
        if (_habits[i].categoryId == id) {
          _habits[i] = _habits[i].copyWith(categoryId: null);
        }
      }
    });
    notifyListeners();
  }

  Future<void> reorderCategories(List<String> orderedIds) async {
    await _mutate(() async {
      await _dao.reorderCategories(orderedIds);
      for (var i = 0; i < orderedIds.length; i++) {
        final index = _categories.indexWhere((c) => c.id == orderedIds[i]);
        if (index >= 0 && !_categories[index].deleted) {
          _categories[index] =
              _categories[index].copyWith(sortOrder: i);
        }
      }
    });
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 本机设置
  // ---------------------------------------------------------------------------

  Future<void> setSoundEnabled(bool enabled) async {
    await _mutate(() async {
      await _dao.setMeta('sound_enabled', enabled ? '1' : '0');
      _soundEnabled = enabled;
    });
    notifyListeners();
  }

  Future<void> setCheckInSound(String soundId) async {
    final option = checkInSoundOptionById(soundId);
    await _mutate(() async {
      await _dao.setMeta('check_in_sound', option.id);
      _checkInSoundId = option.id;
    });
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 统计（基于内存缓存，同步计算）
  // ---------------------------------------------------------------------------

  /// 到 [today] 为止的连续打卡天数（只统计统一计划日 `Habit.isScheduledOn`）。
  /// 按星期模式下空或含非法 weekdays 时安全返回 0；以最早打卡日期为下界，
  /// 不限制天数上限，并保留创建日前补卡计入连续天数的行为。
  int currentStreak(Habit habit, DateTime today) {
    final weekdays = habit.weekdays;
    if (habit.scheduleType != 'interval' &&
        (weekdays.isEmpty || weekdays.any((d) => d < 1 || d > 7))) {
      return 0;
    }
    final checkedDays = _activeDays[habit.id];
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
