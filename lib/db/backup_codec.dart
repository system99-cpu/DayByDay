import 'dart:convert';

import '../models/habit.dart';
import 'habit_dao.dart';

/// 备份信封 v2 编解码。
///
/// v2 结构：`{"version":2,"data":{"habits":[...],"checkIns":[...],"meta":{"deviceId":"..."}}}`。
/// 同时兼容解析 v1（`checkIns` 为 habitId -> [dateKey] 映射，习惯可能缺少 id/rev 等字段）。
/// 本层只负责格式转换，不触碰数据库；恢复语义由仓库层的 restoreFromBackup 负责。
class BackupCodec {
  static const int currentVersion = 2;

  static Map<String, dynamic> _decode(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('备份内容不是 JSON 对象');
    }
    final inner = decoded['data'];
    final data = inner is Map<String, dynamic> ? inner : decoded;
    return {
      'version': decoded['version'] as int? ?? 1,
      'data': data,
    };
  }

  /// 解析备份为模型列表。v1 缺失 id 时用 UUID 补齐；缺失时间戳时用 fallback 时间。
  static ({int version, List<Habit> habits, List<CheckIn> checkIns})
      parse(String raw, {required int nowMs}) {
    final decoded = _decode(raw);
    final version = decoded['version'] as int;
    final data = decoded['data'] as Map<String, dynamic>;

    final habits = <Habit>[];
    final rawHabits = data['habits'] as List<dynamic>? ?? [];
    for (final item in rawHabits) {
      final json = Map<String, dynamic>.from(item as Map);
      json['id'] ??= newUuid();
      json['createdAtMs'] ??= nowMs;
      json['updatedAtMs'] ??= json['createdAtMs'];
      json['rev'] ??= 1;
      json['dirty'] ??= true;
      habits.add(Habit.fromJson(json));
    }

    final checkIns = <CheckIn>[];
    final rawCheckIns = data['checkIns'];
    if (rawCheckIns is List) {
      // v2：记录数组
      for (final item in rawCheckIns) {
        final json = Map<String, dynamic>.from(item as Map);
        json['id'] ??= newUuid();
        json['createdAtMs'] ??= nowMs;
        json['updatedAtMs'] ??= json['createdAtMs'];
        json['rev'] ??= 1;
        json['dirty'] ??= true;
        checkIns.add(CheckIn.fromJson(json));
      }
    } else if (rawCheckIns is Map) {
      // v1：habitId -> [dateKey]
      rawCheckIns.forEach((habitId, dates) {
        for (final date in (dates as List<dynamic>)) {
          checkIns.add(CheckIn(
            id: newUuid(),
            habitId: habitId as String,
            dateKey: date as String,
            createdAtMs: nowMs,
            updatedAtMs: nowMs,
          ));
        }
      });
    }

    return (version: version, habits: habits, checkIns: checkIns);
  }

  /// 从 DAO 读取全部记录（含 tombstone）并组装 v2 信封。
  static Future<String> export(HabitDao dao) async {
    final habits = await dao.loadHabits();
    final checkIns = await dao.loadCheckIns();
    final deviceId = await dao.getMeta('device_id');
    final payload = {
      'version': currentVersion,
      'data': {
        'habits': habits.map((h) => h.toJson()).toList(),
        'checkIns': checkIns.map((c) => c.toJson()).toList(),
        'meta': {'deviceId': deviceId},
      },
    };
    return jsonEncode(payload);
  }
}
