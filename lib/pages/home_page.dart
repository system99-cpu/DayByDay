import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/habit.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';
import 'habit_edit_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  DateTime _selectedDay = dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final today = dateOnly(DateTime.now());
    final scheduled = repo.activeHabits
        .where((h) => h.isScheduledOn(_selectedDay))
        .toList();
    final done = scheduled.where((h) => repo.isChecked(h, _selectedDay)).length;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: _Header(
                selectedDay: _selectedDay,
                today: today,
                done: done,
                total: scheduled.length,
                onPickDate: _pickDate,
              ),
            ),
            Expanded(
              child: scheduled.isEmpty
                  ? _EmptyToday(onAdd: () => _editHabit())
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      itemCount: scheduled.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, index) {
                        final habit = scheduled[index];
                        return _HabitCard(
                          habit: habit,
                          done: repo.isChecked(habit, _selectedDay),
                          streak: repo.currentStreak(habit, today),
                          onTap: () => repo.toggleCheckIn(habit, _selectedDay),
                          onLongPress: () => _showHabitActions(habit),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editHabit(),
        icon: const Icon(Icons.add),
        label: const Text('新习惯'),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      helpText: '选择日期',
    );
    if (picked != null) setState(() => _selectedDay = dateOnly(picked));
  }

  Future<void> _editHabit([Habit? habit]) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => HabitEditPage(habit: habit)),
    );
    // 编辑页直接写入 repository；这里只刷新日期分区。
    if (mounted) setState(() {});
  }

  void _showHabitActions(Habit habit) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑习惯'),
              onTap: () {
                Navigator.pop(sheetContext);
                _editHabit(habit);
              },
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('归档（停止展示）'),
              onTap: () {
                context.read<HabitRepository>().archiveHabit(habit.id);
                Navigator.pop(sheetContext);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error),
              title: Text('删除',
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
              onTap: () {
                context.read<HabitRepository>().deleteHabit(habit.id);
                Navigator.pop(sheetContext);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.selectedDay,
    required this.today,
    required this.done,
    required this.total,
    required this.onPickDate,
  });

  final DateTime selectedDay;
  final DateTime today;
  final int done;
  final int total;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = isSameDay(selectedDay, today);
    final weekday = kWeekdayNames[selectedDay.weekday - 1];
    final progress = total == 0 ? 0.0 : done / total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: onPickDate,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isToday
                          ? '今天 · ${selectedDay.month}月${selectedDay.day}日 周$weekday'
                          : '${selectedDay.year}年${selectedDay.month}月${selectedDay.day}日 周$weekday',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      total == 0 ? '今天还没有安排习惯' : '已完成 $done / $total',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.habit,
    required this.done,
    required this.streak,
    required this.onTap,
    required this.onLongPress,
  });

  final Habit habit;
  final bool done;
  final int streak;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final color = habit.color;
    return GestureDetector(
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: done ? color.withValues(alpha: 0.10) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color:
                done ? color.withValues(alpha: 0.45) : const Color(0xFFEDECF5),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(habit.icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    habit.name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? color : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      habit.scheduleLabel,
                      if (habit.reminder.isNotEmpty) '提醒 ${habit.reminder}',
                      if (streak > 0) '连续 $streak 天',
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(24),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? color : Colors.transparent,
                  border: Border.all(color: color, width: 2),
                ),
                child: Icon(
                  Icons.check,
                  size: 22,
                  color: done ? Colors.white : color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyToday extends StatelessWidget {
  const _EmptyToday({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.emoji_events_outlined,
                size: 72, color: scheme.primary.withValues(alpha: 0.55)),
            const SizedBox(height: 16),
            const Text(
              '开始第一个小习惯',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              '每天打卡，积累连续天数。点击下方按钮创建习惯。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('创建习惯'),
            ),
          ],
        ),
      ),
    );
  }
}
