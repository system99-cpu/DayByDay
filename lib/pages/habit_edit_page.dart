import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/habit.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';

class HabitEditPage extends StatefulWidget {
  const HabitEditPage({super.key, this.habit});

  /// 为空表示新建。
  final Habit? habit;

  @override
  State<HabitEditPage> createState() => _HabitEditPageState();
}

class _HabitEditPageState extends State<HabitEditPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _noteController;
  late IconData _icon;
  late Color _color;
  late Set<int> _weekdays;
  late String _reminder;

  bool get _isEditing => widget.habit != null;

  @override
  void initState() {
    super.initState();
    final habit = widget.habit;
    _nameController = TextEditingController(text: habit?.name ?? '');
    _noteController = TextEditingController(text: habit?.note ?? '');
    _icon = habit?.icon ?? kHabitIcons.first;
    _color = habit?.color ?? kHabitColors.first;
    _weekdays = (habit?.weekdays ?? [1, 2, 3, 4, 5, 6, 7]).toSet();
    _reminder = habit?.reminder ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑习惯' : '新习惯'),
        actions: [
          if (_isEditing)
            IconButton(
              tooltip: '删除',
              onPressed: _confirmDelete,
              icon: Icon(Icons.delete_outline, color: scheme.error),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _previewCard(scheme),
          const SizedBox(height: 20),
          TextField(
            controller: _nameController,
            maxLength: 20,
            decoration: const InputDecoration(
              labelText: '习惯名称',
              hintText: '例如：早起、喝水、阅读',
              counterText: '',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          _sectionLabel('频率', scheme),
          const SizedBox(height: 8),
          _weekdaySelector(),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ActionChip(
                label: const Text('每天'),
                onPressed: () => setState(() => _weekdays = {1, 2, 3, 4, 5, 6, 7}),
              ),
              ActionChip(
                label: const Text('工作日'),
                onPressed: () => setState(() => _weekdays = {1, 2, 3, 4, 5}),
              ),
              ActionChip(
                label: const Text('周末'),
                onPressed: () => setState(() => _weekdays = {6, 7}),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _sectionLabel('图标', scheme),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final icon in kHabitIcons)
                _IconOption(
                  icon: icon,
                  selected: icon.codePoint == _icon.codePoint,
                  color: _color,
                  onTap: () => setState(() => _icon = icon),
                ),
            ],
          ),
          const SizedBox(height: 20),
          _sectionLabel('颜色', scheme),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final color in kHabitColors)
                _ColorOption(
                  color: color,
                  selected: color.toARGB32() == _color.toARGB32(),
                  onTap: () => setState(() => _color = color),
                ),
            ],
          ),
          const SizedBox(height: 20),
          _sectionLabel('提醒', scheme),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.notifications_none,
                color: scheme.onSurfaceVariant),
            title: Text(_reminder.isEmpty ? '不提醒' : '每天 $_reminder 提醒'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: _pickReminder,
                  child: Text(_reminder.isEmpty ? '设置时间' : '修改'),
                ),
                if (_reminder.isNotEmpty)
                  IconButton(
                    tooltip: '清除提醒',
                    onPressed: () => setState(() => _reminder = ''),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
          ),
          TextField(
            controller: _noteController,
            maxLines: 2,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: '备注（可选）',
              hintText: '提醒自己为什么要坚持',
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _save,
            child: Text(_isEditing ? '保存' : '创建习惯'),
          ),
        ],
      ),
    );
  }

  Widget _previewCard(ColorScheme scheme) {
    final name = _nameController.text.trim();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _color.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(_icon, color: _color, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? '习惯名称预览' : name,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: name.isEmpty ? scheme.outline : null,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _scheduleLabel(),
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
    );
  }

  String _scheduleLabel() {
    if (_weekdays.isEmpty) return '未选择日期';
    final draft = Habit(
      id: 'preview',
      name: '',
      iconCodePoint: _icon.codePoint,
      colorValue: _color.toARGB32(),
      weekdays: _weekdays.toList()..sort(),
      createdAtMs: 0,
      updatedAtMs: 0,
    );
    return draft.scheduleLabel;
  }

  Widget _sectionLabel(String text, ColorScheme scheme) => Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      );

  Widget _weekdaySelector() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          GestureDetector(
            onTap: () {
              setState(() {
                final day = i + 1;
                if (_weekdays.contains(day)) {
                  _weekdays.remove(day);
                } else {
                  _weekdays.add(day);
                }
              });
            },
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _weekdays.contains(i + 1)
                    ? _color
                    : _color.withValues(alpha: 0.10),
              ),
              child: Text(
                kWeekdayNames[i],
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _weekdays.contains(i + 1) ? Colors.white : _color,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _pickReminder() async {
    final initial = _reminder.isEmpty
        ? const TimeOfDay(hour: 8, minute: 0)
        : TimeOfDay(
            hour: int.parse(_reminder.split(':')[0]),
            minute: int.parse(_reminder.split(':')[1]),
          );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    setState(() {
      _reminder =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写习惯名称')),
      );
      return;
    }
    if (_weekdays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少选择一天')),
      );
      return;
    }
    final repo = context.read<HabitRepository>();
    final existing = widget.habit;
    if (existing == null) {
      repo.addHabit(
        name: name,
        icon: _icon,
        color: _color,
        weekdays: _weekdays.toList(),
        reminder: _reminder,
        note: _noteController.text.trim(),
      );
    } else {
      repo.updateHabit(existing.copyWith(
        name: name,
        iconCodePoint: _icon.codePoint,
        colorValue: _color.toARGB32(),
        weekdays: _weekdays.toList(),
        reminder: _reminder,
        note: _noteController.text.trim(),
      ));
    }
    Navigator.of(context).pop();
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这个习惯？'),
        content: const Text('打卡记录会一并隐藏，删除后无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(64, 40),
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    context.read<HabitRepository>().deleteHabit(widget.habit!.id);
    Navigator.of(context).pop();
  }
}

class _IconOption extends StatelessWidget {
  const _IconOption({
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? color.withValues(alpha: 0.22)
              : const Color(0xFFF1F0F7),
          border: selected ? Border.all(color: color, width: 1.5) : null,
        ),
        child: Icon(icon, size: 22, color: selected ? color : null),
      ),
    );
  }
}

class _ColorOption extends StatelessWidget {
  const _ColorOption({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: selected
              ? Border.all(color: Colors.white, width: 3)
              : null,
          boxShadow: selected
              ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8)]
              : null,
        ),
        child: selected
            ? const Icon(Icons.check, color: Colors.white, size: 18)
            : null,
      ),
    );
  }
}
