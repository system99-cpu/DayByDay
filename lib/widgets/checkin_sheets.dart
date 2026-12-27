import 'package:flutter/material.dart' hide Text;

import '../l10n/app_localizations.dart';
import '../l10n/l10n_text.dart';
import '../models/habit.dart';
import '../pages/history_page.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';
import 'confirm_dialogs.dart';
/// P5 打卡成功与日志弹层。
/// 返回 null 表示跳过/下滑/返回（不修改备注）；返回 String 表示保存该文本（可为空串）。
Future<String?> showPostNoteSheet(
  BuildContext context, {
  required Habit habit,
  required DateTime day,
  required String initialNote,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isDismissible: false,
    enableDrag: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PostNoteSheet(
      habit: habit,
      day: day,
      initialNote: initialNote,
    ),
  );
}

class _PostNoteSheet extends StatefulWidget {
  const _PostNoteSheet({
    required this.habit,
    required this.day,
    required this.initialNote,
  });

  final Habit habit;
  final DateTime day;
  final String initialNote;

  @override
  State<_PostNoteSheet> createState() => _PostNoteSheetState();
}

class _PostNoteSheetState extends State<_PostNoteSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final habit = widget.habit;
    final showEncouragement =
        habit.encouragementEnabled && habit.encouragementText.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle, color: scheme.primary),
                const SizedBox(width: 6),
                const Text(
                  '打卡成功',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  '${widget.day.month}月${widget.day.day}日',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(habit.icon, color: habit.color, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${habit.name} · 周${kWeekdayNames[widget.day.weekday - 1]}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            if (showEncouragement) ...[
              const SizedBox(height: 6),
              Text(
                habit.encouragementText,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              maxLines: 5,
              minLines: 2,
              maxLength: 500,
              autofocus: false,
              decoration: const InputDecoration(
                hintText: tr('写点此刻的感受……（可选）'),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('跳过'),
                ),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(96, 44)),
                  onPressed: () => Navigator.pop(context, _controller.text),
                  child: const Text('保存'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// P6 完成详情弹层；返回 true 表示已撤销打卡。
Future<bool> showCompletionDetail(
  BuildContext context, {
  required HabitRepository repo,
  required Habit habit,
  required DateTime day,
  required CheckIn checkIn,
  required bool allowUndo,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CompletionDetailSheet(
      repo: repo,
      habit: habit,
      day: day,
      checkIn: checkIn,
      allowUndo: allowUndo,
    ),
  );
  return result == true;
}

class _CompletionDetailSheet extends StatefulWidget {
  const _CompletionDetailSheet({
    required this.repo,
    required this.habit,
    required this.day,
    required this.checkIn,
    required this.allowUndo,
  });

  final HabitRepository repo;
  final Habit habit;
  final DateTime day;
  final CheckIn checkIn;
  final bool allowUndo;

  @override
  State<_CompletionDetailSheet> createState() => _CompletionDetailSheetState();
}

class _CompletionDetailSheetState extends State<_CompletionDetailSheet> {
  late String _note;

  @override
  void initState() {
    super.initState();
    _note = widget.checkIn.note;
  }

  Future<void> _editNote() async {
    final edited = await showEditNoteDialog(context, initial: _note);
    if (edited == null || !mounted) return;
    try {
      final saved = await widget.repo
          .updateCheckInNote(widget.habit, widget.day, edited);
      if (saved == null || !mounted) return;
      setState(() => _note = saved.note);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('保存失败，请重试')),
      );
    }
  }

  Future<void> _undo() async {
    final confirmed = await confirmUndoCheckIn(context, widget.day);
    if (!confirmed || !mounted) return;
    try {
      await widget.repo.undoCheckIn(widget.habit, widget.day);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('撤销失败，请重试')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final habit = widget.habit;
    final completedMs =
        widget.checkIn.completedAtMs > 0 ? widget.checkIn.completedAtMs : widget.checkIn.createdAtMs;
    final today = dateOnly(DateTime.now());
    final completedLabel = isSameDay(widget.day, today)
        ? '完成时间 ${clockLabel(completedMs)}'
        : '完成时间 ${fullDateTimeLabel(completedMs)}';
    final showEncouragement =
        habit.encouragementEnabled && habit.encouragementText.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: habit.color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(habit.icon, color: habit.color, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          habit.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${dayLabel(widget.day)} · $completedLabel',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (showEncouragement) ...[
                const SizedBox(height: 10),
                Text(
                  habit.encouragementText,
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F0F7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '打卡日志',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: _editNote,
                          child: const Text('编辑日志'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _note.isEmpty ? '还没有日志' : _note,
                      style: TextStyle(
                        fontSize: 13,
                        color: _note.isEmpty
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (widget.allowUndo) ...[
                    TextButton(
                      onPressed: _undo,
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      child: const Text('撤销打卡'),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (widget.allowUndo)
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => HistoryPage(habitId: habit.id),
                          ),
                        );
                      },
                      child: const Text('历史记录'),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 编辑日志弹层：允许空串清空；返回 null 表示取消。
Future<String?> showEditNoteDialog(
  BuildContext context, {
  required String initial,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _EditNoteDialog(initial: initial),
  );
}

class _EditNoteDialog extends StatefulWidget {
  const _EditNoteDialog({required this.initial});

  final String initial;

  @override
  State<_EditNoteDialog> createState() => _EditNoteDialogState();
}

class _EditNoteDialogState extends State<_EditNoteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑日志'),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          controller: _controller,
          maxLines: 5,
          maxLength: 500,
          decoration: const InputDecoration(hintText: tr('写点此刻的感受……')),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
