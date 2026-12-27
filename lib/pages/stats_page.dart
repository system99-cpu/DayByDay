import 'dart:math' as math;

import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/l10n_text.dart';
import '../models/habit.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';
/// 统计页：连续天数、近 14 天完成趋势与各习惯表现。
class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final today = dateOnly(DateTime.now());
    final month = DateTime(today.year, today.month, 1);
    final summary = repo.monthSummary(month, today);
    final habits = repo.activeHabits;
    final trend = repo.completionTrend(today);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('统计')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: '本月完成',
                  value: '${summary.done}',
                  suffix: '/ ${summary.scheduled} 次',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: '本月完成率',
                  value: summary.scheduled == 0
                      ? '--'
                      : '${(summary.done / summary.scheduled * 100).round()}',
                  suffix: '%',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: '近 14 天完成趋势',
            child: _TrendChart(values: trend),
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: '习惯表现',
            child: habits.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '还没有习惯，先去首页创建吧。',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : Column(
                    children: [
                      for (final habit in habits)
                        _HabitStatsRow(habit: habit, repo: repo, today: today),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.suffix,
  });

  final String label;
  final String value;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(width: 4),
              Text(suffix,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.values});

  final List<double?> values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (values.every((v) => v == null)) {
      return Text(
        '最近两周没有需要打卡的日子',
        style: TextStyle(color: scheme.onSurfaceVariant),
      );
    }
    return SizedBox(
      height: 140,
      child: CustomPaint(
        size: const Size(double.infinity, 140),
        painter: _BarPainter(values: values, color: scheme.primary),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({required this.values, required this.color});

  final List<double?> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const bottomPad = 18.0;
    const topPad = 6.0;
    final chartHeight = size.height - bottomPad - topPad;
    final slot = size.width / values.length;
    final barWidth = math.min(16.0, slot * 0.55);
    final textStyle = TextStyle(
      color: color.withValues(alpha: 0.55),
      fontSize: 10,
    );

    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.15)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - bottomPad),
      Offset(size.width, size.height - bottomPad),
      linePaint,
    );

    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      final cx = slot * i + slot / 2;
      if (value == null) continue;
      final height = math.max(3.0, chartHeight * value);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - barWidth / 2, size.height - bottomPad - height,
            barWidth, height),
        const Radius.circular(4),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = color.withValues(alpha: 0.35 + 0.55 * value),
      );
      final text = '${(value * 100).round()}';
      final tp = TextPainter(
        text: TextSpan(text: text, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(cx - tp.width / 2, size.height - bottomPad + 4),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class _HabitStatsRow extends StatelessWidget {
  const _HabitStatsRow({
    required this.habit,
    required this.repo,
    required this.today,
  });

  final Habit habit;
  final HabitRepository repo;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final streak = repo.currentStreak(habit, today);
    final best = repo.longestStreak(habit, today);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: habit.color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(habit.icon, size: 20, color: habit.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(habit.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(habit.scheduleLabel,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('连续 $streak 天',
                  style: TextStyle(fontWeight: FontWeight.w600, color: habit.color)),
              Text('最长 $best 天',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            ],
          ),
        ],
      ),
    );
  }
}
