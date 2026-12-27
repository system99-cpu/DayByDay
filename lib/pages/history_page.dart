import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/l10n_text.dart';
import '../models/habit.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';
import '../widgets/checkin_sheets.dart';
/// P7 历史记录页：所有未软删除习惯（含已归档）的有效打卡，或单习惯历史。
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, this.habitId});

  final String? habitId;

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final scheme = Theme.of(context).colorScheme;
    final List<CheckInRecord> records;
    if (habitId == null) {
      records = repo.allCheckInRecords();
    } else {
      Habit? habit;
      for (final h in repo.visibleHabits) {
        if (h.id == habitId) {
          habit = h;
          break;
        }
      }
      final list = repo.checkInsForHabit(habitId!);
      records = [
        if (habit != null)
          for (final c in list) CheckInRecord(habit: habit, checkIn: c),
      ];
    }

    return Scaffold(
      appBar: AppBar(title: const Text('历史记录')),
      body: records.isEmpty
          ? const Center(child: Text('还没有打卡记录'))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: records.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, index) {
                final record = records[index];
                final checkIn = record.checkIn;
                final habit = record.habit;
                final completedMs = checkIn.completedAtMs > 0
                    ? checkIn.completedAtMs
                    : checkIn.createdAtMs;
                final day = parseDateKey(checkIn.dateKey);
                return Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: habit.color.withValues(alpha: 0.16),
                      child: Icon(habit.icon, color: habit.color, size: 20),
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            habit.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (habit.archived) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '已归档',
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        Text(
                          '${dayLabel(day)} · 完成 ${clockLabel(completedMs)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          checkIn.note.isEmpty ? '无日志' : checkIn.note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: checkIn.note.isEmpty
                                ? scheme.outline
                                : scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      showCompletionDetail(
                        context,
                        repo: repo,
                        habit: habit,
                        day: day,
                        checkIn: checkIn,
                        allowUndo: false,
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}
