import 'dart:convert';

import '../l10n/app_localizations.dart';
import '../models/habit.dart';

/// 把当前习惯状态整理成原生调度器使用的提醒配置快照。
///
/// 只包含未删除、未归档且有有效提醒时间的习惯；`suppressToday` 表示今天
/// 已达到每日目标（原生端据此取消今天尚未触发的提醒）。
class ReminderPlan {
  const ReminderPlan._();

  static List<Map<String, Object?>> buildConfigs({
    required Iterable<Habit> habits,
    required bool Function(Habit habit) targetReachedToday,
  }) {
    final result = <Map<String, Object?>>[];
    for (final habit in habits) {
      if (habit.deleted || habit.archived) continue;
      final specs = habit.reminderSpecs;
      if (specs.isEmpty) continue;
      result.add(<String, Object?>{
        'habitId': habit.id,
        'habitName': habit.name,
        'calendarTitle': tr('至千里：${habit.name}'),
        'calendarDescription': tr('到时间打卡了'),
        'scheduleType': habit.scheduleType,
        'weekdays': habit.weekdays,
        'intervalDays': habit.intervalDays,
        'startDate': habit.startDate,
        'endDate': habit.endDate,
        'times': [
          for (final spec in specs)
            <String, Object?>{
              'time': spec.time,
              'repeatCount': spec.repeatCount.clamp(1, 3),
              'soundRepeatCount': spec.soundRepeatCount.clamp(1, 3),
            },
        ],
        'soundUri': habit.reminderSoundUri,
        'suppressToday': targetReachedToday(habit),
      });
    }
    return result;
  }

  static String buildJson({
    required Iterable<Habit> habits,
    required bool Function(Habit habit) targetReachedToday,
  }) {
    return jsonEncode(
      buildConfigs(habits: habits, targetReachedToday: targetReachedToday),
    );
  }
}
