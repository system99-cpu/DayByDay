import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/habit.dart';
import '../storage/legacy_prefs.dart';
import 'habit_dao.dart';

/// SharedPreferences(v1) → SQLite 一次性迁移。
///
/// 保证：
/// 1. 迁移前不删除旧 key；
/// 2. 全部插入在单个事务内完成，失败自动回滚；
/// 3. 事务提交后才写入 `migrated_from_prefs=1`；
/// 4. 可重复执行：标记命中直接跳过；即使标记丢失，INSERT OR IGNORE 也不重复。
class Migrator {
  Migrator._();

  static const String migratedKey = 'migrated_from_prefs';

  /// 返回格式/校验错误原因；成功或无需迁移时返回 null。
  /// 数据库写入异常不会被吞掉，会向上抛出（事务由 sqflite 回滚）。
  static Future<String?> run({
    required Database db,
    required LegacyPrefs legacy,
    required int nowMs,
  }) async {
    final dao = HabitDao(db);
    if (await dao.getMeta(migratedKey) == '1') return null;

    final raw = await legacy.readLegacyRaw();
    if (raw == null || raw.trim().isEmpty) {
      // 全新安装，无旧数据可迁移。
      await dao.setMeta(migratedKey, '1');
      return null;
    }

    final result = _parseLegacy(raw, nowMs);
    if (result.parsed == null) {
      // 旧数据损坏或校验失败：不启动事务、不写完成标记，保留旧 key 与旧数据。
      final reason = result.error ?? '旧版备份格式不正确';
      debugPrint('旧版备份解析失败，跳过迁移并保留原数据：$reason');
      return reason;
    }
    final parsed = result.parsed!;

    await db.transaction((txn) async {
      for (final habit in parsed.habits) {
        await txn.insert(
          'habits',
          {
            'id': habit.id,
            'name': habit.name,
            'icon_code_point': habit.iconCodePoint,
            'color_value': habit.colorValue,
            'weekdays': habit.weekdays.join(','),
            'reminder': habit.reminder,
            'note': habit.note,
            'archived': habit.archived ? 1 : 0,
            'created_at': habit.createdAtMs,
            'updated_at': habit.updatedAtMs,
            'rev': habit.rev,
            'dirty': 1,
            'deleted_at': habit.deletedAtMs,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final c in parsed.checkIns) {
        await txn.insert(
          'check_ins',
          {
            'id': c.id,
            'habit_id': c.habitId,
            'date': c.dateKey,
            'created_at': c.createdAtMs,
            'updated_at': c.updatedAtMs,
            'rev': c.rev,
            'dirty': 1,
            'deleted_at': c.deletedAtMs,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await txn.insert(
        'meta',
        {'key': migratedKey, 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    return null;
  }

  /// 解析 v1 备份文本；格式或 weekdays 校验错误时 parsed 为 null 并给出原因。
  static ({
    ({List<Habit> habits, List<CheckIn> checkIns})? parsed,
    String? error,
  }) _parseLegacy(
    String raw,
    int nowMs,
  ) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return (parsed: null, error: '旧版备份不是 JSON 对象');
      }
      final data = decoded['data'] is Map<String, dynamic>
          ? decoded['data'] as Map<String, dynamic>
          : decoded;

      final habits = <Habit>[];
      for (final item in (data['habits'] as List<dynamic>? ?? [])) {
        final json = Map<String, dynamic>.from(item as Map);
        final id = (json['id'] as String?)?.isNotEmpty == true
            ? json['id'] as String
            : _legacyId(json['name'] as String? ?? '', json['createdAtMs'] as int?);
        final created = json['createdAtMs'] as int? ?? nowMs;
        final weekdays = _parseLegacyWeekdays(json);
        if (weekdays == null) {
          return (parsed: null, error: '习惯 weekdays 为空或含非法值');
        }
        habits.add(Habit(
          id: id,
          name: json['name'] as String? ?? '',
          iconCodePoint: json['iconCodePoint'] as int? ?? 0,
          colorValue: json['colorValue'] as int? ?? 0,
          weekdays: weekdays,
          reminder: json['reminder'] as String? ?? '',
          note: json['note'] as String? ?? '',
          archived: json['archived'] as bool? ?? false,
          createdAtMs: created,
          updatedAtMs: json['updatedAtMs'] as int? ?? created,
          rev: 1,
          dirty: true,
          deletedAtMs: (json['deleted'] as bool? ?? false) ? nowMs : null,
        ));
      }

      final checkIns = <CheckIn>[];
      final rawCheckIns = data['checkIns'];
      if (rawCheckIns is Map) {
        // v1：habitId -> [dateKey]
        rawCheckIns.forEach((habitId, dates) {
          for (final date in (dates as List<dynamic>)) {
            checkIns.add(CheckIn(
              id: _legacyId('checkin:$habitId', null, date: date),
              habitId: habitId as String,
              dateKey: date as String,
              createdAtMs: nowMs,
              updatedAtMs: nowMs,
            ));
          }
        });
      } else if (rawCheckIns is List) {
        for (final item in rawCheckIns) {
          final json = Map<String, dynamic>.from(item as Map);
          final created = json['createdAtMs'] as int? ?? nowMs;
          checkIns.add(CheckIn(
            id: (json['id'] as String?)?.isNotEmpty == true
                ? json['id'] as String
                : newUuid(),
            habitId: json['habitId'] as String? ?? '',
            dateKey: json['date'] as String? ?? '',
            createdAtMs: created,
            updatedAtMs: json['updatedAtMs'] as int? ?? created,
            rev: 1,
            dirty: true,
            deletedAtMs: json['deletedAt'] as int?,
          ));
        }
      }
      checkIns.removeWhere((c) => c.habitId.isEmpty || c.dateKey.isEmpty);
      return (parsed: (habits: habits, checkIns: checkIns), error: null);
    } catch (e) {
      debugPrint('解析旧版备份异常: $e');
      return (parsed: null, error: '旧版备份解析异常: $e');
    }
  }

  /// 旧迁移规则只新增 weekdays 校验：
  /// 缺失键（或 null）保持默认每天；显式值必须是非空 1..7 整数数组。
  static List<int>? _parseLegacyWeekdays(Map<String, dynamic> json) {
    if (!json.containsKey('weekdays') || json['weekdays'] == null) {
      return [1, 2, 3, 4, 5, 6, 7];
    }
    final raw = json['weekdays'];
    if (raw is! List || raw.isEmpty) return null;
    final result = <int>[];
    for (final item in raw) {
      if (item is! int || item < 1 || item > 7) return null;
      result.add(item);
    }
    return result;
  }

  /// 旧版记录缺少 id 时生成确定性 UUID（v5），保证迁移重试幂等、不产生重复。
  static String _legacyId(String name, int? createdAtMs, {String? date}) {
    final seed = date != null
        ? 'legacy-checkin:$name:$date'
        : 'legacy-habit:$name:${createdAtMs ?? 0}';
    return const Uuid().v5(Namespace.url.value, seed);
  }
}
