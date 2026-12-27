import 'package:flutter/material.dart' hide Text;

import '../l10n/l10n_text.dart';
import '../models/habit.dart';
/// 删除习惯两步确认；任一步取消返回 false。
Future<bool> confirmDeleteHabit(BuildContext context, Habit habit) async {
  final first = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('删除「${habit.name}」？'),
      content: const Text(
        '删除后，该习惯及其打卡记录将不再显示在今日、日历和统计中。'
        '历史打卡数据仍保留在本机备份里，但无法在应用内恢复。建议优先选择归档。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('继续删除'),
        ),
      ],
    ),
  );
  if (first != true || !context.mounted) return false;
  final second = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('再次确认删除'),
      content: Text('此操作不可在界面撤销。确定删除「${habit.name}」？'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('返回'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(96, 40),
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('确认删除'),
        ),
      ],
    ),
  );
  return second == true;
}

/// 撤销打卡确认。
Future<bool> confirmUndoCheckIn(BuildContext context, DateTime day) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('撤销 ${day.month}月${day.day}日 的打卡？'),
      content: const Text('撤销后该习惯会回到待完成列表。已填写的日志会保留。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(80, 40),
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('撤销'),
        ),
      ],
    ),
  );
  return result == true;
}
