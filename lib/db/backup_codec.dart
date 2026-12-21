import 'dart:convert';

import '../models/habit.dart';
import 'habit_dao.dart';

/// 备份信封 v2 编解码。
///
/// v2 结构：`{"version":2,"data":{"habits":[...],"checkIns":[...],"meta":{"deviceId":"..."}}}`。
/// `meta` 为可选元数据：导出时写出，解析/恢复时不依赖也不校验。
/// 同时兼容解析 v1（`checkIns` 为 habitId -> [dateKey] 映射，习惯可能缺少 id/rev 等字段）。
/// 本层只负责格式转换与导入前校验，不触碰数据库；恢复语义由仓库层的 restoreFromBackup 负责。
class BackupCodec {
  static const int currentVersion = 2;

  static final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static Map<String, dynamic> _asMap(Object? value, String what) {
    if (value is! Map) throw FormatException('$what 不是 JSON 对象');
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) throw FormatException('$what 含非法键');
      result[key] = entry.value;
    }
    return result;
  }

  static int _requireInt(Map<String, dynamic> json, String key, String what) {
    if (!json.containsKey(key) || json[key] is! int) {
      throw FormatException('$what 缺少或含非法 $key');
    }
    return json[key] as int;
  }

  static int? _requireNullableInt(
    Map<String, dynamic> json,
    String key,
    String what,
  ) {
    if (!json.containsKey(key)) throw FormatException('$what 缺少 $key');
    final value = json[key];
    if (value == null) return null;
    if (value is! int) throw FormatException('$what 的 $key 必须是整数');
    return value;
  }

  static int? _optionalInt(
    Map<String, dynamic> json,
    String key,
    String what,
  ) {
    if (!json.containsKey(key)) return null;
    final value = json[key];
    if (value == null) return null;
    if (value is! int) throw FormatException('$what 的 $key 必须是整数');
    return value;
  }

  static String _requireString(
    Map<String, dynamic> json,
    String key,
    String what,
  ) {
    if (!json.containsKey(key) || json[key] is! String) {
      throw FormatException('$what 缺少或含非法 $key');
    }
    return json[key] as String;
  }

  static String? _optionalString(
    Map<String, dynamic> json,
    String key,
    String what,
  ) {
    if (!json.containsKey(key) || json[key] == null) return null;
    final value = json[key];
    if (value is! String) throw FormatException('$what 的 $key 必须是字符串');
    return value;
  }

  static bool _requireBool(Map<String, dynamic> json, String key, String what) {
    if (!json.containsKey(key) || json[key] is! bool) {
      throw FormatException('$what 缺少或含非法 $key');
    }
    return json[key] as bool;
  }

  static bool? _optionalBool(
    Map<String, dynamic> json,
    String key,
    String what,
  ) {
    if (!json.containsKey(key)) return null;
    final value = json[key];
    if (value == null) return null;
    if (value is! bool) throw FormatException('$what 的 $key 必须是布尔值');
    return value;
  }

  static void _validateDate(String value) {
    final match = _datePattern.firstMatch(value);
    if (match == null) throw FormatException('打卡日期格式不正确: $value');
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) {
      throw FormatException('打卡日期无效: $value');
    }
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      throw FormatException('打卡日期无效: $value');
    }
  }

  static Map<String, dynamic> _decode(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('备份内容不是合法 JSON');
    }
    final root = _asMap(decoded, '备份内容');

    final rawVersion = root['version'];
    int version;
    Map<String, dynamic> data;
    if (root.containsKey('version') && rawVersion == null) {
      throw const FormatException('备份版本不能为空');
    }
    if (!root.containsKey('version')) {
      version = 1;
      if (root.containsKey('data')) {
        data = _asMap(root['data'], '备份 data');
      } else {
        data = root;
      }
    } else if (rawVersion is int && rawVersion == 1) {
      version = 1;
      if (root.containsKey('data')) {
        data = _asMap(root['data'], '备份 data');
      } else {
        data = root;
      }
    } else if (rawVersion is int && rawVersion == 2) {
      version = 2;
      if (!root.containsKey('data')) {
        throw const FormatException('v2 备份缺少 data');
      }
      data = _asMap(root['data'], '备份 data');
    } else if (rawVersion is! int) {
      throw const FormatException('备份版本必须是整数');
    } else {
      throw FormatException('不支持的备份版本: $rawVersion');
    }

    if (!data.containsKey('habits')) {
      throw const FormatException('备份缺少 habits');
    }
    if (!data.containsKey('checkIns')) {
      throw const FormatException('备份缺少 checkIns');
    }
    if (data['habits'] is! List) {
      throw const FormatException('备份 habits 必须是数组');
    }
    final rawCheckIns = data['checkIns'];
    if (version == 2) {
      if (rawCheckIns is! List) {
        throw const FormatException('v2 备份 checkIns 必须是数组');
      }
    } else if (rawCheckIns is! List && rawCheckIns is! Map) {
      throw const FormatException('备份 checkIns 格式不正确');
    }
    return {
      'version': version,
      'data': data,
    };
  }

  static Map<String, dynamic> _validateV1Habit(
    Map<String, dynamic> json,
    int nowMs,
  ) {
    final name = json['name'];
    if (name is! String || name.isEmpty) {
      throw const FormatException('v1 习惯缺少 name');
    }
    final rawId = json['id'];
    if (rawId != null && rawId is! String) {
      throw const FormatException('习惯 id 格式不正确');
    }
    final normalized = <String, dynamic>{
      'id': rawId is String && rawId.isNotEmpty ? rawId : newUuid(),
      'name': name,
      'weekdays': parseWeekdaysStrict(json['weekdays']),
    };
    final icon = _optionalInt(json, 'iconCodePoint', '习惯');
    if (icon != null) normalized['iconCodePoint'] = icon;
    final color = _optionalInt(json, 'colorValue', '习惯');
    if (color != null) normalized['colorValue'] = color;
    final reminder = _optionalString(json, 'reminder', '习惯');
    if (reminder != null) normalized['reminder'] = reminder;
    final note = _optionalString(json, 'note', '习惯');
    if (note != null) normalized['note'] = note;
    final createdAt = _optionalInt(json, 'createdAtMs', '习惯') ?? nowMs;
    normalized['createdAtMs'] = createdAt;
    normalized['updatedAtMs'] =
        _optionalInt(json, 'updatedAtMs', '习惯') ?? createdAt;
    final archived = _optionalBool(json, 'archived', '习惯');
    if (archived != null) normalized['archived'] = archived;
    final rev = _optionalInt(json, 'rev', '习惯');
    if (rev != null) normalized['rev'] = rev;
    final dirty = _optionalBool(json, 'dirty', '习惯');
    if (dirty != null) normalized['dirty'] = dirty;
    final deleted = _optionalBool(json, 'deleted', '习惯') ?? false;
    final deletedAt = _optionalInt(json, 'deletedAt', '习惯');
    if (deletedAt != null) {
      normalized['deletedAt'] = deletedAt;
    } else if (deleted) {
      normalized['deletedAt'] = nowMs;
    }
    return normalized;
  }

  static Map<String, dynamic> _validateV2Habit(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('v2 习惯缺少 id');
    }
    final name = json['name'];
    if (name is! String || name.isEmpty) {
      throw const FormatException('v2 习惯缺少 name');
    }
    return <String, dynamic>{
      'id': id,
      'name': name,
      'iconCodePoint': _requireInt(json, 'iconCodePoint', '习惯'),
      'colorValue': _requireInt(json, 'colorValue', '习惯'),
      'weekdays': parseWeekdaysStrict(json['weekdays']),
      'reminder': _requireString(json, 'reminder', '习惯'),
      'note': _requireString(json, 'note', '习惯'),
      'createdAtMs': _requireInt(json, 'createdAtMs', '习惯'),
      'updatedAtMs': _requireInt(json, 'updatedAtMs', '习惯'),
      'archived': _requireBool(json, 'archived', '习惯'),
      'rev': _requireInt(json, 'rev', '习惯'),
      'dirty': _requireBool(json, 'dirty', '习惯'),
      'deletedAt': _requireNullableInt(json, 'deletedAt', '习惯'),
    };
  }

  static Map<String, dynamic> _validateV1CheckIn(
    Map<String, dynamic> json,
    int nowMs,
  ) {
    final habitId = json['habitId'];
    if (habitId is! String || habitId.isEmpty) {
      throw const FormatException('打卡记录缺少 habitId');
    }
    final date = json['date'];
    if (date is! String || date.isEmpty) {
      throw const FormatException('打卡记录缺少 date');
    }
    final rawId = json['id'];
    if (rawId != null && rawId is! String) {
      throw const FormatException('打卡记录 id 格式不正确');
    }
    final createdAt = _optionalInt(json, 'createdAtMs', '打卡记录') ?? nowMs;
    return <String, dynamic>{
      'id': rawId is String && rawId.isNotEmpty ? rawId : newUuid(),
      'habitId': habitId,
      'date': date,
      'createdAtMs': createdAt,
      'updatedAtMs':
          _optionalInt(json, 'updatedAtMs', '打卡记录') ?? createdAt,
      'rev': _optionalInt(json, 'rev', '打卡记录') ?? 1,
      'dirty': _optionalBool(json, 'dirty', '打卡记录') ?? true,
      'deletedAt': _optionalInt(json, 'deletedAt', '打卡记录'),
    };
  }

  static Map<String, dynamic> _validateV2CheckIn(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('v2 打卡记录缺少 id');
    }
    final habitId = json['habitId'];
    if (habitId is! String || habitId.isEmpty) {
      throw const FormatException('v2 打卡记录缺少 habitId');
    }
    final date = json['date'];
    if (date is! String || date.isEmpty) {
      throw const FormatException('v2 打卡记录缺少 date');
    }
    _validateDate(date);
    return <String, dynamic>{
      'id': id,
      'habitId': habitId,
      'date': date,
      'createdAtMs': _requireInt(json, 'createdAtMs', '打卡记录'),
      'updatedAtMs': _requireInt(json, 'updatedAtMs', '打卡记录'),
      'rev': _requireInt(json, 'rev', '打卡记录'),
      'dirty': _requireBool(json, 'dirty', '打卡记录'),
      'deletedAt': _requireNullableInt(json, 'deletedAt', '打卡记录'),
    };
  }

  /// 解析备份为模型列表，并在写库前完成结构、类型、日期、重复与孤儿校验。
  /// v1 缺失 id 时用 UUID 补齐；缺失时间戳时用 fallback 时间。
  static ({int version, List<Habit> habits, List<CheckIn> checkIns})
      parse(String raw, {required int nowMs}) {
    final decoded = _decode(raw);
    final version = decoded['version'] as int;
    final data = decoded['data'] as Map<String, dynamic>;

    final habits = <Habit>[];
    final habitIds = <String>{};
    for (final item in data['habits'] as List<dynamic>) {
      final json = _asMap(item, '习惯记录');
      final normalized = version == 2
          ? _validateV2Habit(json)
          : _validateV1Habit(json, nowMs);
      final habit = Habit.fromJson(normalized);
      if (!habitIds.add(habit.id)) {
        throw FormatException('备份含重复习惯 id: ${habit.id}');
      }
      habits.add(habit);
    }

    final checkIns = <CheckIn>[];
    final checkInIds = <String>{};
    final pairKeys = <String>{};
    void addCheckIn(CheckIn checkIn) {
      _validateDate(checkIn.dateKey);
      if (!checkInIds.add(checkIn.id)) {
        throw FormatException('备份含重复打卡 id: ${checkIn.id}');
      }
      final pairKey = '${checkIn.habitId}\u0000${checkIn.dateKey}';
      if (!pairKeys.add(pairKey)) {
        throw FormatException(
          '备份含重复打卡记录: ${checkIn.habitId}@${checkIn.dateKey}',
        );
      }
      if (!habitIds.contains(checkIn.habitId)) {
        throw FormatException('打卡记录引用了不存在的习惯: ${checkIn.habitId}');
      }
      checkIns.add(checkIn);
    }

    final rawCheckIns = data['checkIns'];
    if (rawCheckIns is List) {
      for (final item in rawCheckIns) {
        final json = _asMap(item, '打卡记录');
        final normalized = version == 2
            ? _validateV2CheckIn(json)
            : _validateV1CheckIn(json, nowMs);
        addCheckIn(CheckIn.fromJson(normalized));
      }
    } else if (rawCheckIns is Map) {
      // v1：habitId -> [dateKey]
      for (final entry in rawCheckIns.entries) {
        final habitId = entry.key;
        if (habitId is! String || habitId.isEmpty) {
          throw const FormatException('v1 打卡记录缺少 habitId');
        }
        final dates = entry.value;
        if (dates is! List) {
          throw FormatException('v1 打卡日期列表格式不正确: $habitId');
        }
        for (final date in dates) {
          if (date is! String) {
            throw FormatException('v1 打卡日期格式不正确: $habitId');
          }
          addCheckIn(CheckIn(
            id: newUuid(),
            habitId: habitId,
            dateKey: date,
            createdAtMs: nowMs,
            updatedAtMs: nowMs,
          ));
        }
      }
    } else {
      throw const FormatException('备份 checkIns 格式不正确');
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
