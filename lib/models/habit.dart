import 'package:flutter/material.dart';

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
  });

  bool get deleted => deletedAtMs != null;

  bool isScheduledOn(DateTime day) => weekdays.contains(day.weekday);

  String get scheduleLabel {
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

  /// 仅用于修改业务字段；rev/dirty/deletedAt 由仓储层在写入时统一维护。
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
      deletedAtMs: deletedAtMs ?? this.deletedAtMs,
    );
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
    );
  }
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
  final int updatedAtMs;
  final int rev;
  final bool dirty;
  final int? deletedAtMs;

  const CheckIn({
    required this.id,
    required this.habitId,
    required this.dateKey,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.rev = 1,
    this.dirty = true,
    this.deletedAtMs,
  });

  bool get deleted => deletedAtMs != null;

  Map<String, dynamic> toJson() => {
        'id': id,
        'habitId': habitId,
        'date': dateKey,
        'createdAtMs': createdAtMs,
        'updatedAtMs': updatedAtMs,
        'rev': rev,
        'dirty': dirty,
        'deletedAt': deletedAtMs,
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
      updatedAtMs: json['updatedAtMs'] as int? ?? created,
      rev: json['rev'] as int? ?? 1,
      dirty: json['dirty'] as bool? ?? true,
      deletedAtMs: json['deletedAt'] as int?,
    );
  }
}

/// 可选图标（Material Icons 字形，无需额外资源）。
const List<IconData> kHabitIcons = [
  Icons.flag,
  Icons.star,
  Icons.favorite,
  Icons.local_fire_department,
  Icons.self_improvement,
  Icons.menu_book,
  Icons.fitness_center,
  Icons.directions_run,
  Icons.water_drop,
  Icons.bed,
  Icons.brush,
  Icons.music_note,
  Icons.code,
  Icons.fastfood,
  Icons.savings,
  Icons.spa,
];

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
