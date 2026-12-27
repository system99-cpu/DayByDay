import 'dart:convert';

import 'package:flutter/material.dart';

import '../utils/date_utils.dart';

/// 严格解析 weekdays：必须是非空整数数组，取值 1..7；重复值去重并排序。
/// 任何非法输入都抛出 [FormatException]，不做静默修正。
List<int> parseWeekdaysStrict(Object? value) {
  if (value is! List) {
    throw const FormatException('习惯 weekdays 缺失或格式不正确');
  }
  if (value.isEmpty) {
    throw const FormatException('习惯 weekdays 不能为空');
  }
  final days = <int>{};
  for (final item in value) {
    if (item is! int || item < 1 || item > 7) {
      throw const FormatException('习惯 weekdays 含非法值');
    }
    days.add(item);
  }
  return days.toList()..sort();
}

/// 校验 `yyyy-MM-dd` 是否为真实日历日期。
bool isValidDateKey(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return false;
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day;
}

/// 习惯时间段取值：早上、中午、晚上；null 表示未设置。
const List<String> kHabitTimePeriods = ['morning', 'noon', 'evening'];

/// 时间段中文名；未知值回退为“未设置”。
String habitTimePeriodLabel(String? value) {
  switch (value) {
    case 'morning':
      return '早上';
    case 'noon':
      return '中午';
    case 'evening':
      return '晚上';
    default:
      return '未设置';
  }
}

/// 时间段默认排序分钟数（未填写提醒时间时使用）。
const Map<String, int> kHabitTimePeriodDefaultMinutes = {
  'morning': 6 * 60,
  'noon': 12 * 60,
  'evening': 18 * 60,
};

/// 单条提醒设置：时间（HH:mm）、重复次数（1–3，间隔 5 分钟）与声音重复次数（1–3）。
class ReminderSpec {
  const ReminderSpec({
    required this.time,
    required this.repeatCount,
    this.soundRepeatCount = 1,
  });

  final String time;
  final int repeatCount;
  final int soundRepeatCount;
}

/// 习惯模型。
///
/// 同步预留字段：`rev`（修订号）、`dirty`（有未同步变更）、`deletedAtMs`（软删除时间，NULL 表示未删除）。
/// 本阶段不实现同步，仅保证字段齐全、每次本地写自增 rev。
class Habit {
  final String id;
  final String name;
  final int iconCodePoint;
  final int colorValue;

  /// 1=周一 ... 7=周日
  final List<int> weekdays;

  /// 提醒时间，格式 "HH:mm"，为空表示不提醒。仅保存，通知能力后续接入。
  final String reminder;
  final String note;
  final int createdAtMs;
  final int updatedAtMs;
  final bool archived;
  final int rev;
  final bool dirty;

  /// 软删除时间；null 表示未删除。
  final int? deletedAtMs;

  /// 分类 id；null 表示未分类。
  final String? categoryId;

  /// 'weekdays' 或 'interval'。
  final String scheduleType;
  final int? intervalDays;
  final String? startDate;
  final String? endDate;
  final bool precheckEnabled;
  final String precheckContent;
  final bool postNoteEnabled;
  final bool encouragementEnabled;
  final String encouragementText;

  /// 每日目标次数（当前日期生效的缓存值）。
  final int dailyTargetCount;

  /// 多提醒时间 JSON 数组字符串。
  final String reminderTimes;

  /// 系统提示音 URI；null 表示系统默认。
  final String? reminderSoundUri;

  /// 系统提示音名称；null 时显示“系统默认”。
  final String? reminderSoundName;

  /// 时间段：'morning' / 'noon' / 'evening'；null 表示未设置。
  final String? timePeriod;

  const Habit({
    required this.id,
    required this.name,
    required this.iconCodePoint,
    required this.colorValue,
    required this.weekdays,
    this.reminder = '',
    this.note = '',
    required this.createdAtMs,
    required this.updatedAtMs,
    this.archived = false,
    this.rev = 1,
    this.dirty = true,
    this.deletedAtMs,
    this.categoryId,
    this.scheduleType = 'weekdays',
    this.intervalDays,
    this.startDate,
    this.endDate,
    this.precheckEnabled = false,
    this.precheckContent = '',
    this.postNoteEnabled = false,
    this.encouragementEnabled = false,
    this.encouragementText = '',
    this.dailyTargetCount = 1,
    this.reminderTimes = '[]',
    this.reminderSoundUri,
    this.reminderSoundName,
    this.timePeriod,
  });

  bool get deleted => deletedAtMs != null;

  /// 统一的计划日判定：今日、日历、补卡、月统计、趋势与连续天数都只调用它。
  ///
  /// 间隔模式：开始日期为第 0 个计划日，按 [`daysBetween`] 的 UTC 日历日差
  /// 对 N 取模；开始日期之前与结束日期之后都不是计划日。
  bool isScheduledOn(DateTime day) {
    final d = dateOnly(day);
    if (scheduleType == 'interval') {
      final n = intervalDays;
      final start = _parseDateKeyOrNull(startDate);
      if (n == null || n < 2 || n > 365 || start == null) return false;
      if (d.isBefore(start)) return false;
      final end = _parseDateKeyOrNull(endDate);
      if (end != null && d.isAfter(end)) return false;
      return daysBetween(start, d) % n == 0;
    }
    // weekdays 模式；未知 scheduleType 安全回退为按星期判定。
    return weekdays.contains(d.weekday);
  }

  /// 解析 `yyyy-MM-dd`；null 或非法返回 null（读取侧防御）。
  static DateTime? _parseDateKeyOrNull(String? key) {
    if (key == null || !isValidDateKey(key)) return null;
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  String get scheduleLabel {
    if (scheduleType == 'interval') {
      final n = intervalDays;
      if (n == null || n < 2 || n > 365) return '频率异常';
      return endDate == null ? '每隔 $n 天' : '每隔 $n 天 · 至 $endDate';
    }
    if (weekdays.isEmpty) return '未设置';
    if (weekdays.any((d) => d < 1 || d > 7)) return '频率异常';
    final sorted = [...weekdays]..sort();
    if (sorted.length == 7) return '每天';
    if (sorted.length == 5 &&
        sorted[0] == 1 &&
        sorted[1] == 2 &&
        sorted[2] == 3 &&
        sorted[3] == 4 &&
        sorted[4] == 5) {
      return '工作日';
    }
    if (sorted.length == 2 && sorted[0] == 6 && sorted[1] == 7) {
      return '周末';
    }
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    return '每周${sorted.map((d) => names[d - 1]).join('、')}';
  }

  // ignore: non_const_argument_for_const_parameter
  IconData get icon => IconData(iconCodePoint, fontFamily: 'MaterialIcons');

  Color get color => Color(colorValue);

  static const Object _unset = Object();

  /// 仅用于修改业务字段；rev/dirty/deletedAt 由仓储层在写入时统一维护。
  ///
  /// 可空字段（categoryId/intervalDays/startDate/endDate）传入显式 `null`
  /// 表示清空，不传表示保持原值。
  Habit copyWith({
    String? name,
    int? iconCodePoint,
    int? colorValue,
    List<int>? weekdays,
    String? reminder,
    String? note,
    int? createdAtMs,
    int? updatedAtMs,
    bool? archived,
    int? rev,
    bool? dirty,
    int? deletedAtMs,
    bool clearDeletedAt = false,
    Object? categoryId = _unset,
    String? scheduleType,
    Object? intervalDays = _unset,
    Object? startDate = _unset,
    Object? endDate = _unset,
    bool? precheckEnabled,
    String? precheckContent,
    bool? postNoteEnabled,
    bool? encouragementEnabled,
    String? encouragementText,
    int? dailyTargetCount,
    String? reminderTimes,
    Object? reminderSoundUri = _unset,
    Object? reminderSoundName = _unset,
    Object? timePeriod = _unset,
  }) {
    return Habit(
      id: id,
      name: name ?? this.name,
      iconCodePoint: iconCodePoint ?? this.iconCodePoint,
      colorValue: colorValue ?? this.colorValue,
      weekdays: weekdays ?? this.weekdays,
      reminder: reminder ?? this.reminder,
      note: note ?? this.note,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      archived: archived ?? this.archived,
      rev: rev ?? this.rev,
      dirty: dirty ?? this.dirty,
      deletedAtMs: clearDeletedAt ? null : (deletedAtMs ?? this.deletedAtMs),
      categoryId: identical(categoryId, _unset)
          ? this.categoryId
          : categoryId as String?,
      scheduleType: scheduleType ?? this.scheduleType,
      intervalDays: identical(intervalDays, _unset)
          ? this.intervalDays
          : intervalDays as int?,
      startDate: identical(startDate, _unset)
          ? this.startDate
          : startDate as String?,
      endDate:
          identical(endDate, _unset) ? this.endDate : endDate as String?,
      precheckEnabled: precheckEnabled ?? this.precheckEnabled,
      precheckContent: precheckContent ?? this.precheckContent,
      postNoteEnabled: postNoteEnabled ?? this.postNoteEnabled,
      encouragementEnabled:
          encouragementEnabled ?? this.encouragementEnabled,
      encouragementText: encouragementText ?? this.encouragementText,
      dailyTargetCount: dailyTargetCount ?? this.dailyTargetCount,
      reminderTimes: reminderTimes ?? this.reminderTimes,
      reminderSoundUri: identical(reminderSoundUri, _unset)
          ? this.reminderSoundUri
          : reminderSoundUri as String?,
      reminderSoundName: identical(reminderSoundName, _unset)
          ? this.reminderSoundName
          : reminderSoundName as String?,
      timePeriod:
          identical(timePeriod, _unset) ? this.timePeriod : timePeriod as String?,
    );
  }

  /// 解析提醒时间列表（"HH:mm"），忽略非法项。
  List<String> get reminderTimeStrings {
    final result = <String>[];
    try {
      final decoded = jsonDecode(reminderTimes);
      if (decoded is List) {
        for (final item in decoded) {
          final raw = item is Map ? item['time'] : item;
          if (raw is! String) continue;
          final time = raw.trim();
          if (_reminderMinutes(time) != null) result.add(time);
        }
      }
    } catch (_) {}
    if (result.isEmpty && _reminderMinutes(reminder) != null) {
      result.add(reminder.trim());
    }
    return result;
  }

  /// 解析提醒时间与重复次数（供定时提醒调度使用）。
  ///
  /// 忽略非法项；重复次数限定 1–3；同一时间出现多次时取最大重复次数，
  /// 并按时间升序返回。无有效项时回退到旧 `reminder` 字段（重复 1 次）。
  List<ReminderSpec> get reminderSpecs {
    final mergedRepeat = <String, int>{};
    final mergedSound = <String, int>{};
    void add(String raw, int repeat, int soundRepeat) {
      final time = raw.trim();
      if (_reminderMinutes(time) == null) return;
      final count = repeat.clamp(1, 3);
      final sound = soundRepeat.clamp(1, 3);
      final current = mergedRepeat[time];
      if (current == null || count > current) {
        mergedRepeat[time] = count;
        mergedSound[time] = sound;
      }
    }

    try {
      final decoded = jsonDecode(reminderTimes);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            final raw = item['time'];
            if (raw is! String) continue;
            final rc = item['repeatCount'];
            var repeat = 1;
            if (rc is int && rc >= 1) {
              repeat = rc;
            } else if (rc is num && rc >= 1) {
              repeat = rc.round();
            }
            final sc = item['soundRepeatCount'];
            var soundRepeat = 1;
            if (sc is int && sc >= 1) {
              soundRepeat = sc;
            } else if (sc is num && sc >= 1) {
              soundRepeat = sc.round();
            }
            add(raw, repeat, soundRepeat);
          } else if (item is String) {
            add(item, 1, 1);
          }
        }
      }
    } catch (_) {}
    if (mergedRepeat.isEmpty && _reminderMinutes(reminder) != null) {
      add(reminder, 1, 1);
    }
    final times = mergedRepeat.keys.toList()..sort();
    return [
      for (final time in times)
        ReminderSpec(
          time: time,
          repeatCount: mergedRepeat[time]!,
          soundRepeatCount: mergedSound[time] ?? 1,
        ),
    ];
  }

  /// 最早提醒时间的分钟数；无有效提醒时间返回 null。
  int? get earliestReminderMinutes {
    int? earliest;
    for (final time in reminderTimeStrings) {
      final minutes = _reminderMinutes(time);
      if (minutes == null) continue;
      if (earliest == null || minutes < earliest) earliest = minutes;
    }
    return earliest;
  }

  /// 待完成排序用时间（分钟）：最早提醒时间优先，否则用时间段默认时间，
  /// 都未设置返回 null（排在有时间的习惯之后）。
  int? get timeSortMinutes {
    final reminderMinutes = earliestReminderMinutes;
    if (reminderMinutes != null) return reminderMinutes;
    final period = timePeriod;
    if (period == null) return null;
    return kHabitTimePeriodDefaultMinutes[period];
  }

  static int? _reminderMinutes(String value) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  static int _timePeriodOrder(String? period) {
    final index = kHabitTimePeriods.indexOf(period ?? '');
    return index < 0 ? kHabitTimePeriods.length : index;
  }

  /// 按时间从早到晚比较：有时间的在前，无时间的在后；
  /// 时间相同时依次按时间段、创建时间、id 稳定排序。
  static int compareByTime(Habit a, Habit b) {
    final ka = a.timeSortMinutes;
    final kb = b.timeSortMinutes;
    if (ka != kb) {
      if (ka == null) return 1;
      if (kb == null) return -1;
      return ka.compareTo(kb);
    }
    final periodCompare =
        _timePeriodOrder(a.timePeriod).compareTo(_timePeriodOrder(b.timePeriod));
    if (periodCompare != 0) return periodCompare;
    final createdCompare = a.createdAtMs.compareTo(b.createdAtMs);
    if (createdCompare != 0) return createdCompare;
    return a.id.compareTo(b.id);
  }

  /// 保存前校验（中文错误信息）；通过返回 null。
  String? validateForSave() {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return '习惯名称不能为空';
    if (trimmedName.length > 20) return '习惯名称不能超过 20 个字符';
    if (weekdays.isEmpty || weekdays.any((d) => d < 1 || d > 7)) {
      return '星期设置不正确';
    }
    if (scheduleType != 'weekdays' && scheduleType != 'interval') {
      return '周期类型不正确';
    }
    if (scheduleType == 'weekdays') {
      if (intervalDays != null || startDate != null || endDate != null) {
        return '按星期模式下不能设置间隔周期';
      }
    } else {
      final n = intervalDays;
      if (n == null || n < 2 || n > 365) {
        return '周期天数需在 2–365 之间；每天请选择按星期';
      }
      if (startDate == null || !isValidDateKey(startDate!)) {
        return '开始日期不正确';
      }
      if (endDate != null) {
        if (!isValidDateKey(endDate!)) return '结束日期不正确';
        if (endDate!.compareTo(startDate!) < 0) {
          return '结束日期不能早于开始日期';
        }
      }
    }
    if (precheckContent.length > 500) return '打卡前详情不能超过 500 个字符';
    if (precheckEnabled && precheckContent.trim().isEmpty) {
      return '开启打卡前详情时必须填写内容';
    }
    if (encouragementText.length > 60) return '鼓励语不能超过 60 个字符';
    if (encouragementEnabled && encouragementText.trim().isEmpty) {
      return '开启鼓励语时必须填写内容';
    }
    if (timePeriod != null && !kHabitTimePeriods.contains(timePeriod)) {
      return '时间段不正确';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'iconCodePoint': iconCodePoint,
        'colorValue': colorValue,
        'weekdays': weekdays,
        'reminder': reminder,
        'note': note,
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
        'archived': archived,
        'rev': rev,
        'dirty': dirty,
        'deletedAt': deletedAtMs,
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
        'dailyTargetCount': dailyTargetCount,
        'reminderTimes': _decodeReminderTimes(reminderTimes),
        'reminderSoundUri': reminderSoundUri,
        'reminderSoundName': reminderSoundName,
        'timePeriod': timePeriod,
      };

  factory Habit.fromJson(Map<String, dynamic> json) {
    return Habit(
      id: (json['id'] as String?)?.isNotEmpty == true
          ? json['id'] as String
          : throw const FormatException('习惯缺少 id'),
      name: json['name'] as String? ?? '',
      iconCodePoint: json['iconCodePoint'] as int? ?? Icons.flag.codePoint,
      colorValue: json['colorValue'] as int? ?? 0xFF6C8CFF,
      weekdays: parseWeekdaysStrict(json['weekdays']),
      reminder: json['reminder'] as String? ?? '',
      note: json['note'] as String? ?? '',
      createdAtMs: json['createdAtMs'] as int? ?? 0,
      updatedAtMs: json['updatedAtMs'] as int? ?? 0,
      archived: json['archived'] as bool? ?? false,
      rev: json['rev'] as int? ?? 1,
      dirty: json['dirty'] as bool? ?? true,
      deletedAtMs: json['deletedAt'] as int?,
      categoryId: json['categoryId'] as String?,
      scheduleType: json['scheduleType'] as String? ?? 'weekdays',
      intervalDays: json['intervalDays'] as int?,
      startDate: json['startDate'] as String?,
      endDate: json['endDate'] as String?,
      precheckEnabled: json['precheckEnabled'] as bool? ?? false,
      precheckContent: json['precheckContent'] as String? ?? '',
      postNoteEnabled: json['postNoteEnabled'] as bool? ?? false,
      encouragementEnabled: json['encouragementEnabled'] as bool? ?? false,
      encouragementText: json['encouragementText'] as String? ?? '',
      dailyTargetCount: json['dailyTargetCount'] as int? ?? 1,
      reminderTimes: _encodeReminderTimes(json['reminderTimes']),
      reminderSoundUri: json['reminderSoundUri'] as String?,
      reminderSoundName: json['reminderSoundName'] as String?,
      timePeriod: kHabitTimePeriods.contains(json['timePeriod'])
          ? json['timePeriod'] as String
          : null,
    );
  }
}

String _encodeReminderTimes(Object? value) {
  if (value == null) return '[]';
  if (value is String) return value.isEmpty ? '[]' : value;
  try {
    return jsonEncode(value);
  } catch (_) {
    return '[]';
  }
}

List<dynamic> _decodeReminderTimes(String value) {
  try {
    final decoded = jsonDecode(value);
    if (decoded is List) return decoded;
  } catch (_) {}
  return <dynamic>[];
}

/// 打卡记录（事实表）。
///
/// 业务主键为 `(habitId, dateKey)`；`id` 为独立 UUID，便于未来按条同步。
/// 撤销打卡使用 `deletedAtMs` tombstone，不做物理删除。
class CheckIn {
  final String id;
  final String habitId;

  /// 本地自然日 `yyyy-MM-dd`。
  final String dateKey;
  final int createdAtMs;

  /// 最近一次有效打卡时间；0 表示旧数据未写入，读取时回退 `createdAtMs`。
  final int completedAtMs;
  final int updatedAtMs;
  final int rev;
  final bool dirty;
  final int? deletedAtMs;

  /// 打卡后日志（≤500 字）；撤销时保留，再次打卡沿用。
  final String note;

  /// 本次打卡数量；第一阶段固定为 1。
  final int quantity;

  const CheckIn({
    required this.id,
    required this.habitId,
    required this.dateKey,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.completedAtMs = 0,
    this.rev = 1,
    this.dirty = true,
    this.deletedAtMs,
    this.note = '',
    this.quantity = 1,
  });

  bool get deleted => deletedAtMs != null;

  /// 显示与导出用完成时间：0 时回退为 `createdAtMs`。
  int get effectiveCompletedAtMs =>
      completedAtMs > 0 ? completedAtMs : createdAtMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'habitId': habitId,
        'date': dateKey,
        'createdAtMs': createdAtMs,
        'completedAtMs': effectiveCompletedAtMs,
        'updatedAtMs': updatedAtMs,
        'rev': rev,
        'dirty': dirty,
        'deletedAt': deletedAtMs,
        'note': note,
        'quantity': quantity,
      };

  factory CheckIn.fromJson(Map<String, dynamic> json) {
    final habitId = json['habitId'] as String? ?? '';
    final date = json['date'] as String? ?? '';
    if (habitId.isEmpty || date.isEmpty) {
      throw const FormatException('打卡记录缺少 habitId 或 date');
    }
    final created = json['createdAtMs'] as int? ?? 0;
    return CheckIn(
      id: (json['id'] as String?)?.isNotEmpty == true
          ? json['id'] as String
          : '$habitId@$date',
      habitId: habitId,
      dateKey: date,
      createdAtMs: created,
      completedAtMs: json['completedAtMs'] as int? ?? 0,
      updatedAtMs: json['updatedAtMs'] as int? ?? created,
      rev: json['rev'] as int? ?? 1,
      dirty: json['dirty'] as bool? ?? true,
      deletedAtMs: json['deletedAt'] as int?,
      note: json['note'] as String? ?? '',
      quantity: json['quantity'] as int? ?? 1,
    );
  }
}

/// 图标分组（6 类 × 8 个，共 48 个 Flutter 内置 Material Icons）。
/// 旧版 16 个图标全部包含在内，存储仍使用 `iconCodePoint`。
/// Material Icons 字形使用 Apache License 2.0。
class HabitIconGroup {
  final String name;
  final List<IconData> icons;

  const HabitIconGroup(this.name, this.icons);
}

const List<HabitIconGroup> kHabitIconGroups = [
  HabitIconGroup('健康饮食', [
    Icons.favorite,
    Icons.monitor_heart,
    Icons.bed,
    Icons.water_drop,
    Icons.fastfood,
    Icons.local_drink,
    Icons.medication,
    Icons.restaurant,
  ]),
  HabitIconGroup('运动放松', [
    Icons.directions_run,
    Icons.fitness_center,
    Icons.directions_bike,
    Icons.pool,
    Icons.sports_basketball,
    Icons.self_improvement,
    Icons.spa,
    Icons.hiking,
  ]),
  HabitIconGroup('学习成长', [
    Icons.menu_book,
    Icons.school,
    Icons.edit_note,
    Icons.translate,
    Icons.calculate,
    Icons.science,
    Icons.history_edu,
    Icons.psychology,
  ]),
  HabitIconGroup('工作理财', [
    Icons.work_outline,
    Icons.laptop,
    Icons.code,
    Icons.schedule,
    Icons.checklist,
    Icons.lightbulb,
    Icons.task_alt,
    Icons.savings,
  ]),
  HabitIconGroup('生活日常', [
    Icons.cleaning_services,
    Icons.local_laundry_service,
    Icons.shopping_cart,
    Icons.home,
    Icons.pets,
    Icons.local_florist,
    Icons.phone_iphone,
    Icons.payments,
  ]),
  HabitIconGroup('兴趣情绪', [
    Icons.flag,
    Icons.star,
    Icons.sentiment_satisfied,
    Icons.emoji_events,
    Icons.music_note,
    Icons.brush,
    Icons.camera_alt,
    Icons.local_fire_department,
  ]),
];

/// 扁平 48 个可选图标（供现有调用与测试使用）。
final List<IconData> kHabitIcons = List.unmodifiable([
  for (final group in kHabitIconGroups) ...group.icons,
]);

/// 目标次数变更历史记录。
class HabitTargetHistory {
  final int id;
  final String habitId;
  final int dailyTargetCount;
  final String effectiveDate;
  final int createdAtMs;

  const HabitTargetHistory({
    this.id = 0,
    required this.habitId,
    required this.dailyTargetCount,
    required this.effectiveDate,
    required this.createdAtMs,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'habitId': habitId,
        'dailyTargetCount': dailyTargetCount,
        'effectiveDate': effectiveDate,
        'createdAtMs': createdAtMs,
      };

  factory HabitTargetHistory.fromJson(Map<String, dynamic> json) {
    return HabitTargetHistory(
      id: json['id'] as int? ?? 0,
      habitId: json['habitId'] as String? ?? '',
      dailyTargetCount: json['dailyTargetCount'] as int? ?? 1,
      effectiveDate: json['effectiveDate'] as String? ?? '1970-01-01',
      createdAtMs: json['createdAtMs'] as int? ?? 0,
    );
  }
}

/// 可选主题色（同时用于习惯卡片与打卡按钮）。
const List<Color> kHabitColors = [
  Color(0xFF6C8CFF),
  Color(0xFFFF8A80),
  Color(0xFFFFB74D),
  Color(0xFF4DB6AC),
  Color(0xFF9575CD),
  Color(0xFFF06292),
  Color(0xFF81C784),
  Color(0xFF64B5F6),
];
