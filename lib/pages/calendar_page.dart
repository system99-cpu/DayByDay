import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/l10n_text.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';
/// 月历视图：展示每天完成情况、连续记录与月度完成率。
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, this.initialDay});

  final DateTime? initialDay;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late DateTime _month;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final initial = dateOnly(widget.initialDay ?? DateTime.now());
    _selectedDay = initial;
    _month = DateTime(initial.year, initial.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final today = dateOnly(DateTime.now());
    final summary = repo.monthSummary(_month, today);
    final todayScheduled = repo.scheduledCountOn(today);
    final todayDone = repo.doneCountOn(today);

    return Scaffold(
      appBar: AppBar(title: const Text('打卡日历')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _MonthSwitcher(
            month: _month,
            onPrevious: () => setState(() {
              _month = DateTime(_month.year, _month.month - 1, 1);
            }),
            onNext: () => setState(() {
              _month = DateTime(_month.year, _month.month + 1, 1);
            }),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            child: Column(
              children: [
                _WeekdayHeader(),
                const SizedBox(height: 8),
                _MonthGrid(
                  month: _month,
                  selectedDay: _selectedDay,
                  today: today,
                  repo: repo,
                  onSelect: (day) => setState(() => _selectedDay = day),
                ),
                const SizedBox(height: 10),
                _DayRateLegend(scheme: Theme.of(context).colorScheme),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SummaryCard(
            month: _month,
            scheduled: summary.scheduled,
            done: summary.done,
            todayScheduled: todayScheduled,
            todayDone: todayDone,
          ),
          const SizedBox(height: 16),
          _DayDetail(
            day: _selectedDay,
            today: today,
            repo: repo,
          ),
        ],
      ),
    );
  }
}

class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: Text(
            monthTitle(month),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
      ],
    );
  }
}

class _WeekdayHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        for (final name in kWeekdayNames)
          Expanded(
            child: Center(
              child: Text(
                name,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ),
          ),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selectedDay,
    required this.today,
    required this.repo,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime selectedDay;
  final DateTime today;
  final HabitRepository repo;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final leading = first.weekday - 1;
    final days = daysOfMonth(month);
    final cells = <DateTime?>[
      ...List<DateTime?>.filled(leading, null),
      ...days,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 7) {
      rows.add(
        Row(
          children: [
            for (var j = i; j < i + 7; j++)
              Expanded(child: _buildCell(cells[j], scheme)),
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _buildCell(DateTime? day, ColorScheme scheme) {
    if (day == null) return const SizedBox(height: 46);
    final scheduled = repo.scheduledCountOn(day);
    final done = repo.doneCountOn(day);
    final isFuture = day.isAfter(today);
    final isSelected = isSameDay(day, selectedDay);
    final isToday = isSameDay(day, today);

    Color? fill;
    var allDone = false;
    if (scheduled > 0 && !isFuture) {
      allDone = done == scheduled;
      if (allDone) {
        fill = kRateFullColor;
      } else if (done / scheduled > 0.8) {
        fill = kRateAbove80Color;
      } else if (done / scheduled > 0.6) {
        fill = kRateAbove60Color;
      } else {
        fill = kRateLowColor;
      }
    }

    final textColor = isFuture
        ? scheme.outline
        : (allDone ? Colors.white : scheme.onSurface);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelect(day),
      child: Container(
        height: 46,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? scheme.primary
                : (isToday ? scheme.primary.withValues(alpha: 0.5) : Colors.transparent),
            width: isSelected ? 2 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          '${day.day}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected || isToday ? FontWeight.w700 : FontWeight.w400,
            color: textColor,
          ),
        ),
      ),
    );
  }
}

/// 每日完成率配色：按完成率从低到高使用不同色相，方便一眼区分。
/// 红 = 低完成，黄 = 一般，蓝 = 较高，绿 = 全部完成。
const Color kRateLowColor = Color(0xFFF6C4BE); // ≤60%：浅珊瑚红
const Color kRateAbove60Color = Color(0xFFFBE2A0); // >60%：浅琥珀黄
const Color kRateAbove80Color = Color(0xFFB5D8F5); // >80%：浅天蓝
const Color kRateFullColor = Color(0xFF2E9E6E); // 全部完成：实心绿
const Color kDayDoneColor = Color(0xFF2E9E6E); // 当日习惯已完成：绿色勾
const Color kDayMissedColor = Color(0xFFD64545); // 当日习惯未完成：红色叉

/// 日历配色说明：颜色与完成率区间一一对应。
class _DayRateLegend extends StatelessWidget {
  const _DayRateLegend({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    const items = <(Color, String)>[
      (kRateLowColor, '≤60%'),
      (kRateAbove60Color, '>60%'),
      (kRateAbove80Color, '>80%'),
      (kRateFullColor, '全部完成'),
    ];
    final labelColor = scheme.onSurfaceVariant;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 6,
      children: [
        for (final (color, label) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(fontSize: 11, color: labelColor),
              ),
            ],
          ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.month,
    required this.scheduled,
    required this.done,
    required this.todayScheduled,
    required this.todayDone,
  });

  final DateTime month;
  final int scheduled;
  final int done;
  final int todayScheduled;
  final int todayDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rate = scheduled == 0 ? 0 : (done / scheduled * 100).round();
    final todayRate = todayScheduled == 0
        ? null
        : (todayDone / todayScheduled * 100).round();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _stat('本月完成', '$done 次', scheme)),
              Expanded(child: _stat('应打卡', '$scheduled 次', scheme)),
              Expanded(child: _stat('完成率', '$rate%', scheme)),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '今日完成率',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  todayRate == null ? '—' : '$todayRate%',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, ColorScheme scheme) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ],
    );
  }
}

class _DayDetail extends StatelessWidget {
  const _DayDetail({
    required this.day,
    required this.today,
    required this.repo,
  });

  final DateTime day;
  final DateTime today;
  final HabitRepository repo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 只列出所选日期应执行的习惯（未删除、未归档且当天在计划内）。
    final habits = repo.activeHabits.where((h) => h.isScheduledOn(day)).toList();
    final doneCount = habits.where((h) => repo.isChecked(h, day)).length;
    final isFuture = day.isAfter(today);
    final weekday = kWeekdayNames[day.weekday - 1];
    final label = isSameDay(day, today)
        ? '今天 · ${day.month}月${day.day}日'
        : '${day.month}月${day.day}日 周$weekday';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              if (habits.isNotEmpty)
                Text(
                  '完成 $doneCount/${habits.length}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (habits.isEmpty)
            Text(
              '这一天没有安排习惯',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            )
          else
            for (final habit in habits)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(habit.icon, size: 18, color: habit.color),
                    const SizedBox(width: 10),
                    Expanded(child: Text(habit.name)),
                    _dayStatusIcon(
                      done: repo.isChecked(habit, day),
                      isFuture: isFuture,
                      scheme: scheme,
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  /// 状态标识（仅展示，不可点击）：
  /// 已完成 = 绿色勾；今天/过去未完成 = 红色叉；未来日期尚未到期 = 灰色空心圆。
  Widget _dayStatusIcon({
    required bool done,
    required bool isFuture,
    required ColorScheme scheme,
  }) {
    if (done) {
      return const Icon(Icons.check_circle_rounded, size: 22, color: kDayDoneColor);
    }
    if (isFuture) {
      return Icon(Icons.radio_button_unchecked, size: 22, color: scheme.outlineVariant);
    }
    return const Icon(Icons.cancel_rounded, size: 22, color: kDayMissedColor);
  }
}
