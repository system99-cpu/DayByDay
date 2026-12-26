import 'dart:convert';

import '../models/category.dart';
import '../models/habit.dart';
import 'habit_dao.dart';

/// 备份信封 v3 编解码。
///
/// v3 结构：`{"version":3,"data":{"habits":[...],"checkIns":[...],"categories":[...],"meta":{"deviceId":"..."}}}`。
/// `categories` 必填（可为空数组）；`meta` 为可选元数据，仅导出 `deviceId`。
/// 兼容导入 v1（`checkIns` 为 habitId -> [dateKey] 映射，习惯可能缺少 id/rev 等字段）
/// 与 v2（`categories` 与全部新字段取默认值补齐）。
/// 本层只负责格式转换与导入前校验，不触碰数据库；恢复语义由仓库层的 restoreFromBackup 负责。
class BackupCodec {
  static const int currentVersion = 4;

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
    } else if (rawVersion is int && rawVersion == 3) {
      version = 3;
      if (!root.containsKey('data')) {
        throw const FormatException('v3 备份缺少 data');
      }
      data = _asMap(root['data'], '备份 data');
    } else if (rawVersion is int && rawVersion == 4) {
      version = 4;
      if (!root.containsKey('data')) {
        throw const FormatException('v4 备份缺少 data');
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
    if (version == 2 || version == 3) {
      if (rawCheckIns is! List) {
        throw FormatException('v$version 备份 checkIns 必须是数组');
      }
    } else if (rawCheckIns is! List && rawCheckIns is! Map) {
      throw const FormatException('备份 checkIns 格式不正确');
    }
    if (version == 3 || version == 4) {
      if (!data.containsKey('categories')) {
        throw FormatException('v$version 备份缺少 categories');
      }
      if (data['categories'] is! List) {
        throw FormatException('v$version 备份 categories 必须是数组');
      }
    }
    return {
      'version': version,
      'data': data,
    };
  }

  static const Map<String, dynamic> _defaultNewHabitFields = {
    'categoryId': null,
    'scheduleType': 'weekdays',
    'intervalDays': null,
    'startDate': null,
    'endDate': null,
    'precheckEnabled': false,
    'precheckContent': '',
    'postNoteEnabled': false,
    'encouragementEnabled': false,
    'encouragementText': '',
    'timePeriod': null,
  };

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
      ..._defaultNewHabitFields,
    };
    final icon = _optionalInt(json, 'iconCodePoint', '习惯');
    if (icon != null) normalized['iconCodePoint'] = icon;
    final color = _optionalInt(json, 'colorValue', '习惯');
    if (color != null) normalized['colorValue'] = color;
    final reminder = _optionalString(json, 'reminder', '习惯');
    if (reminder != null) normalized['reminder'] = reminder;
    if (reminder != null && reminder.trim().isNotEmpty) {
      normalized['reminderTimes'] = [
        {'time': reminder, 'repeatCount': 1}
      ];
    } else {
      normalized['reminderTimes'] = <dynamic>[];
    }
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
      ..._defaultNewHabitFields,
    };
  }

  static bool _v3OptionalBool(
    Map<String, dynamic> json,
    String key,
    String what,
  ) {
    if (!json.containsKey(key)) return false;
    final value = json[key];
    if (value is! bool) {
      throw FormatException('$what 的 $key 必须是布尔值');
    }
    return value;
  }

  static String? _v3NullableString(
    Map<String, dynamic> json,
    String key,
    String what,
  ) {
    if (!json.containsKey(key) || json[key] == null) return null;
    final value = json[key];
    if (value is! String) throw FormatException('$what 的 $key 必须是字符串');
    return value;
  }

  static Map<String, dynamic> _validateV4Habit(Map<String, dynamic> json) {
    final base = _validateV3Habit(json);
    // dailyTargetCount
    int dailyTargetCount = 1;
    if (json.containsKey('dailyTargetCount') && json['dailyTargetCount'] != null) {
      if (json['dailyTargetCount'] is! int) {
        throw const FormatException('v4 习惯 dailyTargetCount 必须是整数');
      }
      dailyTargetCount = json['dailyTargetCount'] as int;
      if (dailyTargetCount < 1 || dailyTargetCount > 99) {
        throw const FormatException('v4 习惯 dailyTargetCount 超出范围');
      }
    }
    base['dailyTargetCount'] = dailyTargetCount;
    // reminderTimes
    if (json.containsKey('reminderTimes') && json['reminderTimes'] != null) {
      final rt = json['reminderTimes'];
      if (rt is! List && rt is! String) {
        throw const FormatException('v4 习惯 reminderTimes 格式不正确');
      }
      base['reminderTimes'] = rt;
    } else {
      base['reminderTimes'] = <dynamic>[];
    }
    base['reminderSoundUri'] =
        _v3NullableString(json, 'reminderSoundUri', 'v4 习惯');
    base['reminderSoundName'] =
        _v3NullableString(json, 'reminderSoundName', 'v4 习惯');
    // timePeriod（时间段，可选；旧备份缺省为 null）
    final rawTimePeriod = json['timePeriod'];
    if (rawTimePeriod == null) {
      base['timePeriod'] = null;
    } else if (rawTimePeriod is String &&
        kHabitTimePeriods.contains(rawTimePeriod)) {
      base['timePeriod'] = rawTimePeriod;
    } else {
      throw const FormatException('v4 习惯 timePeriod 非法');
    }
    return base;
  }

  static Map<String, dynamic> _validateV3Habit(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('v3 习惯缺少 id');
    }
    final name = json['name'];
    if (name is! String || name.isEmpty) {
      throw const FormatException('v3 习惯缺少 name');
    }

    final rawCategoryId = json['categoryId'];
    String? categoryId;
    if (rawCategoryId != null) {
      if (rawCategoryId is! String || rawCategoryId.isEmpty) {
        throw const FormatException('v3 习惯 categoryId 格式不正确');
      }
      categoryId = rawCategoryId;
    }

    final rawScheduleType = json['scheduleType'];
    final String scheduleType;
    if (rawScheduleType == null) {
      scheduleType = 'weekdays';
    } else if (rawScheduleType == 'weekdays' ||
        rawScheduleType == 'interval') {
      scheduleType = rawScheduleType as String;
    } else {
      throw const FormatException('v3 习惯 scheduleType 非法');
    }

    final rawIntervalDays = json['intervalDays'];
    int? intervalDays;
    if (rawIntervalDays != null) {
      if (rawIntervalDays is! int) {
        throw const FormatException('v3 习惯 intervalDays 必须是整数');
      }
      intervalDays = rawIntervalDays;
    }

    final startDate = _v3NullableString(json, 'startDate', 'v3 习惯');
    final endDate = _v3NullableString(json, 'endDate', 'v3 习惯');

    if (scheduleType == 'weekdays') {
      if (intervalDays != null || startDate != null || endDate != null) {
        throw const FormatException('v3 习惯按星期模式不能设置间隔周期字段');
      }
    } else {
      if (intervalDays == null || intervalDays < 2 || intervalDays > 365) {
        throw const FormatException('v3 习惯 intervalDays 必须在 2–365 之间');
      }
      if (startDate == null) {
        throw const FormatException('v3 习惯 interval 模式缺少 startDate');
      }
      if (!isValidDateKey(startDate)) {
        throw FormatException('v3 习惯 startDate 非法: $startDate');
      }
      if (endDate != null) {
        if (!isValidDateKey(endDate)) {
          throw FormatException('v3 习惯 endDate 非法: $endDate');
        }
        if (endDate.compareTo(startDate) < 0) {
          throw const FormatException('v3 习惯 endDate 不能早于 startDate');
        }
      }
    }

    final precheckEnabled =
        _v3OptionalBool(json, 'precheckEnabled', 'v3 习惯');
    final precheckContent =
        _v3NullableString(json, 'precheckContent', 'v3 习惯') ?? '';
    if (precheckContent.length > 500) {
      throw const FormatException('v3 习惯 precheckContent 超过 500 字');
    }
    if (precheckEnabled && precheckContent.trim().isEmpty) {
      throw const FormatException('v3 习惯开启打卡前详情但内容为空');
    }

    final postNoteEnabled =
        _v3OptionalBool(json, 'postNoteEnabled', 'v3 习惯');
    final encouragementEnabled =
        _v3OptionalBool(json, 'encouragementEnabled', 'v3 习惯');
    final encouragementText =
        _v3NullableString(json, 'encouragementText', 'v3 习惯') ?? '';
    if (encouragementText.length > 60) {
      throw const FormatException('v3 习惯 encouragementText 超过 60 字');
    }
    if (encouragementEnabled && encouragementText.trim().isEmpty) {
      throw const FormatException('v3 习惯开启鼓励语但文本为空');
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
      'completedAtMs': createdAt,
      'updatedAtMs':
          _optionalInt(json, 'updatedAtMs', '打卡记录') ?? createdAt,
      'rev': _optionalInt(json, 'rev', '打卡记录') ?? 1,
      'dirty': _optionalBool(json, 'dirty', '打卡记录') ?? true,
      'deletedAt': _optionalInt(json, 'deletedAt', '打卡记录'),
      'note': '',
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
    final createdAt = _requireInt(json, 'createdAtMs', '打卡记录');
    return <String, dynamic>{
      'id': id,
      'habitId': habitId,
      'date': date,
      'createdAtMs': createdAt,
      'completedAtMs': createdAt,
      'updatedAtMs': _requireInt(json, 'updatedAtMs', '打卡记录'),
      'rev': _requireInt(json, 'rev', '打卡记录'),
      'dirty': _requireBool(json, 'dirty', '打卡记录'),
      'deletedAt': _requireNullableInt(json, 'deletedAt', '打卡记录'),
      'note': '',
    };
  }

  static Map<String, dynamic> _validateV4CheckIn(Map<String, dynamic> json) {
    final base = _validateV3CheckIn(json);
    int quantity = 1;
    if (json.containsKey('quantity') && json['quantity'] != null) {
      if (json['quantity'] is! int) {
        throw const FormatException('v4 打卡记录 quantity 必须是整数');
      }
      quantity = json['quantity'] as int;
      if (quantity < 1) {
        throw const FormatException('v4 打卡记录 quantity 必须 >= 1');
      }
    }
    base['quantity'] = quantity;
    return base;
  }

  static Map<String, dynamic> _validateV3CheckIn(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('v3 打卡记录缺少 id');
    }
    final habitId = json['habitId'];
    if (habitId is! String || habitId.isEmpty) {
      throw const FormatException('v3 打卡记录缺少 habitId');
    }
    final date = json['date'];
    if (date is! String || date.isEmpty) {
      throw const FormatException('v3 打卡记录缺少 date');
    }
    _validateDate(date);
    final createdAt = _requireInt(json, 'createdAtMs', '打卡记录');

    // 时间归一化在写入数据库时执行（见 HabitDao.replaceAll）：
    // effectiveCreatedAt = createdAtMs > 0 ? createdAtMs : nowMs；
    // effectiveCompletedAtMs = completedAtMs > 0 ? completedAtMs : effectiveCreatedAt；
    // completed_at = max(effectiveCompletedAtMs, effectiveCreatedAt)。
    // 因此原始 completedAtMs < createdAtMs 不拒绝，由恢复流程向上取齐。
    final rawCompletedAt = json['completedAtMs'];
    int completedAtMs;
    if (rawCompletedAt == null) {
      completedAtMs = createdAt;
    } else if (rawCompletedAt is! int) {
      throw const FormatException('v3 打卡记录 completedAtMs 必须是整数');
    } else {
      completedAtMs = rawCompletedAt;
    }

    final rawNote = json['note'];
    String note = '';
    if (rawNote != null) {
      if (rawNote is! String) {
        throw const FormatException('v3 打卡记录 note 必须是字符串');
      }
      note = rawNote;
    }
    if (note.length > 500) {
      throw const FormatException('v3 打卡记录 note 超过 500 字');
    }

    return <String, dynamic>{
      'id': id,
      'habitId': habitId,
      'date': date,
      'createdAtMs': createdAt,
      'completedAtMs': completedAtMs,
      'updatedAtMs': _requireInt(json, 'updatedAtMs', '打卡记录'),
      'rev': _requireInt(json, 'rev', '打卡记录'),
      'dirty': _requireBool(json, 'dirty', '打卡记录'),
      'deletedAt': _requireNullableInt(json, 'deletedAt', '打卡记录'),
      'note': note,
    };
  }

  static Category _validateV3Category(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('v3 分类缺少 id');
    }
    final rawName = json['name'];
    if (rawName is! String) {
      throw const FormatException('v3 分类缺少 name');
    }
    final name = rawName.trim();
    if (name.isEmpty || name.length > 20) {
      throw const FormatException('v3 分类名称长度必须为 1–20 个字符');
    }
    final dirty = _requireBool(json, 'dirty', '分类');
    return Category(
      id: id,
      name: name,
      sortOrder: _requireInt(json, 'sortOrder', '分类'),
      createdAtMs: _requireInt(json, 'createdAtMs', '分类'),
      updatedAtMs: _requireInt(json, 'updatedAtMs', '分类'),
      rev: _requireInt(json, 'rev', '分类'),
      dirty: dirty,
      deletedAtMs: _requireNullableInt(json, 'deletedAt', '分类'),
    );
  }

  /// 解析备份为模型列表，并在写库前完成结构、类型、日期、重复、关联校验。
  /// v1 缺失 id 时用 UUID 补齐；缺失时间戳时用 nowMs 兜底。
  /// v1/v2 的新字段按冻结版默认值补齐；v3 分类缺失/非法引用等直接拒绝。
  static ({
    int version,
    List<Habit> habits,
    List<CheckIn> checkIns,
    List<Category> categories,
    List<HabitTargetHistory> targetHistories,
  }) parse(String raw, {required int nowMs}) {
    final decoded = _decode(raw);
    final version = decoded['version'] as int;
    final data = decoded['data'] as Map<String, dynamic>;

    final categories = <Category>[];
    final categoryById = <String, Category>{};
    if (version == 3 || version == 4) {
      final activeNames = <String>{};
      for (final item in data['categories'] as List<dynamic>) {
        final json = _asMap(item, '分类记录');
        final category = _validateV3Category(json);
        if (categoryById.containsKey(category.id)) {
          throw FormatException('备份含重复分类 id: ${category.id}');
        }
        if (!category.deleted) {
          final lower = category.name.trim().toLowerCase();
          if (!activeNames.add(lower)) {
            throw FormatException('备份含重名分类: ${category.name}');
          }
        }
        categoryById[category.id] = category;
        categories.add(category);
      }
    }

    final habits = <Habit>[];
    final habitIds = <String>{};
    final targetHistories = <HabitTargetHistory>[];
    for (final item in data['habits'] as List<dynamic>) {
      final json = _asMap(item, '习惯记录');
      final Map<String, dynamic> normalized;
      if (version == 4) {
        normalized = _validateV4Habit(json);
      } else if (version == 3) {
        normalized = _validateV3Habit(json);
      } else if (version == 2) {
        normalized = _validateV2Habit(json);
      } else {
        normalized = _validateV1Habit(json, nowMs);
      }
      final habit = Habit.fromJson(normalized);
      if (!habitIds.add(habit.id)) {
        throw FormatException('备份含重复习惯 id: ${habit.id}');
      }
      if (version == 3 && habit.categoryId != null) {
        final category = categoryById[habit.categoryId];
        if (category == null) {
          throw FormatException('习惯引用了不存在的分类: ${habit.categoryId}');
        }
        if (category.deleted) {
          throw FormatException('习惯引用了已删除的分类: ${habit.categoryId}');
        }
      }
      habits.add(habit);
      // 目标历史
      if (version == 4) {
        final rawHistory = json['targetHistory'];
        if (rawHistory != null) {
          if (rawHistory is! List) {
            throw const FormatException('v4 习惯 targetHistory 必须是数组');
          }
          final historyKeys = <String>{};
          for (final item in rawHistory) {
            final hjson = _asMap(item, '目标历史记录');
            final th = HabitTargetHistory.fromJson({
              'id': hjson['id'],
              'habitId': habit.id,
              'dailyTargetCount': hjson['dailyTargetCount'],
              'effectiveDate': hjson['effectiveDate'],
              'createdAtMs': hjson['createdAtMs'] ?? nowMs,
            });
            if (th.dailyTargetCount < 1 || th.dailyTargetCount > 99) {
              throw const FormatException('目标历史 dailyTargetCount 超出范围');
            }
            if (!_datePattern.hasMatch(th.effectiveDate)) {
              throw const FormatException('目标历史 effectiveDate 格式不正确');
            }
            if (!historyKeys.add('${habit.id}|${th.effectiveDate}')) {
              throw const FormatException('目标历史存在重复生效日期');
            }
            targetHistories.add(th);
          }
        }
      } else {
        // v1/v2/v3：生成默认目标历史
        targetHistories.add(HabitTargetHistory(
          habitId: habit.id,
          dailyTargetCount: 1,
          effectiveDate: '1970-01-01',
          createdAtMs: nowMs,
        ));
      }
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
      if (version < 4 && !pairKeys.add(pairKey)) {
        throw FormatException(
          '备份含重复打卡记录: ${checkIn.habitId}@${checkIn.dateKey}',
        );
      }
      if (version >= 4) {
        pairKeys.add(pairKey);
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
        final Map<String, dynamic> normalized;
        if (version == 4) {
          normalized = _validateV4CheckIn(json);
        } else if (version == 3) {
          normalized = _validateV3CheckIn(json);
        } else if (version == 2) {
          normalized = _validateV2CheckIn(json);
        } else {
          normalized = _validateV1CheckIn(json, nowMs);
        }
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
            completedAtMs: nowMs,
            updatedAtMs: nowMs,
          ));
        }
      }
    } else {
      throw const FormatException('备份 checkIns 格式不正确');
    }

    return (
      version: version,
      habits: habits,
      checkIns: checkIns,
      categories: categories,
      targetHistories: targetHistories,
    );
  }

  /// 从 DAO 读取全部记录（含 tombstone）并组装 v3 信封。
  static Future<String> export(HabitDao dao) async {
    final habits = await dao.loadHabits();
    final checkIns = await dao.loadCheckIns();
    final categories = await dao.loadCategories();
    final histories = await dao.loadTargetHistory();
    final deviceId = await dao.getMeta('device_id');
    final byHabit = <String, List<HabitTargetHistory>>{};
    for (final h in histories) {
      byHabit.putIfAbsent(h.habitId, () => <HabitTargetHistory>[]).add(h);
    }
    final todayKey =
        '${DateTime.now().year.toString().padLeft(4, '0')}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}';
    final habitJson = <Map<String, dynamic>>[];
    for (final h in habits) {
      final targets = byHabit[h.id] ?? <HabitTargetHistory>[];
      final candidates = targets
          .where((th) => th.effectiveDate.compareTo(todayKey) <= 0)
          .toList()
        ..sort((a, b) => a.effectiveDate.compareTo(b.effectiveDate));
      final cachedTarget = candidates.isEmpty
          ? h.dailyTargetCount
          : candidates.last.dailyTargetCount;
      var habit = h;
      if (cachedTarget != h.dailyTargetCount) {
        final saved = await dao.updateHabit(h.copyWith(dailyTargetCount: cachedTarget));
        if (saved != null) {
          habit = saved;
        } else {
          habit = h.copyWith(dailyTargetCount: cachedTarget);
        }
      }
      final json = habit.toJson();
      json['targetHistory'] = targets.map((th) => th.toJson()).toList();
      habitJson.add(json);
    }
    final payload = {
      'version': currentVersion,
      'data': {
        'habits': habitJson,
        'checkIns': checkIns.map((c) => c.toJson()).toList(),
        'categories': categories.map((c) => c.toJson()).toList(),
        'meta': {'deviceId': deviceId},
      },
    };
    return jsonEncode(payload);
  }
}
