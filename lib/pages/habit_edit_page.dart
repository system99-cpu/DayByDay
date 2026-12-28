import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_text.dart';
import '../models/habit.dart';
import '../services/reminder_scheduler_service.dart';
import '../services/reminder_sound_service.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';
import '../utils/reminder_sound.dart';
import '../widgets/confirm_dialogs.dart';
import 'categories_page.dart';
import 'history_page.dart';
/// 鼓励语开启且内容为空时的默认文案。
const String kDefaultEncouragement = '每天一小步，也是在前进。';

class _ReminderEntry {
  _ReminderEntry({
    required this.time,
    required this.repeatCount,
    this.soundRepeatCount = 1,
  });

  String time;
  int repeatCount;
  int soundRepeatCount;
}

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
  late String _scheduleType;
  late final TextEditingController _intervalController;
  String? _startDate;
  String? _endDate;
  String? _categoryId;
  String? _timePeriod;
  late final TextEditingController _precheckController;
  late final TextEditingController _encouragementController;
  late final TextEditingController _dailyTargetController;
  bool _precheckEnabled = false;
  bool _postNoteEnabled = false;
  bool _encouragementEnabled = false;

  // 每日目标
  int _dailyTarget = 1;
  late DateTime _targetEffectiveDate;
  int _initialTarget = 1;
  late String _initialEffectiveDate;

  // 多提醒时间
  late List<_ReminderEntry> _reminders;

  // 提醒声音重复次数（所有提醒时间共用）
  int _reminderSoundRepeatCount = 1;

  // 提醒提示音（UX-4）
  String? _reminderSoundUri;
  String? _reminderSoundName;
  final ReminderSoundService _reminderSoundService = ReminderSoundService();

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
    _scheduleType = habit?.scheduleType == 'interval' ? 'interval' : 'weekdays';
    _intervalController = TextEditingController(
      text: (habit?.intervalDays ?? 2).toString(),
    );
    _startDate = habit?.startDate;
    _endDate = habit?.endDate;
    _timePeriod = habit?.timePeriod;
    _categoryId = _timePeriod != null ? null : habit?.categoryId;
    _precheckEnabled = habit?.precheckEnabled ?? false;
    _precheckController = TextEditingController(text: habit?.precheckContent ?? '');
    _postNoteEnabled = habit?.postNoteEnabled ?? false;
    _encouragementEnabled = habit?.encouragementEnabled ?? false;
    _encouragementController =
        TextEditingController(text: habit?.encouragementText ?? '');

    _dailyTarget = habit?.dailyTargetCount ?? 1;
    _initialTarget = _dailyTarget;
    _dailyTargetController = TextEditingController(text: _dailyTarget.toString());
    _targetEffectiveDate = dateOnly(DateTime.now());
    _initialEffectiveDate = dateKey(_targetEffectiveDate);

    _reminders = _parseReminders(habit);

    _reminderSoundRepeatCount = _reminders.isEmpty
        ? 1
        : _reminders.first.soundRepeatCount.clamp(1, 3);

    _reminderSoundUri = habit?.reminderSoundUri;
    _reminderSoundName = habit?.reminderSoundName;
  }

  bool _isValidReminderTime(String value) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value);
    if (match == null) return false;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null) return false;
    return hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;
  }

  int _parseRepeatCount(Object? value) {
    if (value is! int) return 1;
    return value.clamp(1, 3);
  }

  List<_ReminderEntry> _parseReminders(Habit? habit) {
    if (habit == null) return <_ReminderEntry>[];
    final list = <_ReminderEntry>[];
    try {
      final decoded = jsonDecode(habit.reminderTimes);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is! Map) continue;
          final timeValue = item['time'];
          if (timeValue is! String) continue;
          final time = timeValue.trim();
          if (time.isEmpty || !_isValidReminderTime(time)) continue;
          final repeatCount = _parseRepeatCount(item['repeatCount']);
          final soundRepeatCount = _parseRepeatCount(item['soundRepeatCount']);
          list.add(
            _ReminderEntry(
              time: time,
              repeatCount: repeatCount,
              soundRepeatCount: soundRepeatCount,
            ),
          );
        }
      }
    } catch (_) {}
    if (list.isNotEmpty) return list;
    if (habit.reminder.isNotEmpty) {
      return <_ReminderEntry>[
        _ReminderEntry(time: habit.reminder, repeatCount: 1, soundRepeatCount: 1),
      ];
    }
    return <_ReminderEntry>[];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _noteController.dispose();
    _intervalController.dispose();
    _precheckController.dispose();
    _encouragementController.dispose();
    _dailyTargetController.dispose();
    _reminderSoundService.stopPreview();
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
              tooltip: tr('删除'),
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

          // 外观
          _groupTitle('外观', scheme),
          const SizedBox(height: 8),
          _sectionLabel('图标', scheme),
          const SizedBox(height: 8),
          _iconSelector(scheme),
          const SizedBox(height: 12),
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

          // 基本信息
          _groupTitle('基本信息', scheme),
          const SizedBox(height: 8),
          TextField(
            controller: _nameController,
            maxLength: 20,
            decoration: InputDecoration(
              labelText: tr('习惯名称'),
              hintText: tr('例如：早起、喝水、阅读'),
              counterText: '',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          _sectionLabel('分类', scheme),
          const SizedBox(height: 8),
          _categorySelector(scheme),
          if (_timePeriod != null) ...[
            const SizedBox(height: 8),
            _timePeriodSelector(scheme),
          ],
          const SizedBox(height: 4),
          Text(
            '时间段属于分类之一；设置后待完成页会按时间从早到晚排列，填写提醒时间后以最早的提醒时间为准（早 06:00、中 12:00、晚 18:00）。',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),

          // 计划
          _groupTitle('计划', scheme),
          const SizedBox(height: 8),
          _sectionLabel('频率', scheme),
          const SizedBox(height: 8),
          _scheduleModeSelector(),
          const SizedBox(height: 8),
          if (_scheduleType == 'weekdays') ...[
            _weekdaySelector(),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('每天'),
                  onPressed: () =>
                      setState(() => _weekdays = {1, 2, 3, 4, 5, 6, 7}),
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
          ] else
            _intervalEditor(scheme),
          const SizedBox(height: 12),
          _sectionLabel('每日目标次数', scheme),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: TextField(
                  key: const ValueKey('daily-target-field'),
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  controller: _dailyTargetController,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: '1-99',
                  ),
                  onChanged: (v) {
                    final n = int.tryParse(v.trim());
                    if (n != null) setState(() => _dailyTarget = n);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '每次打卡固定 +1',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ListTile(
            key: const ValueKey('target-effective-date'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.event, color: scheme.onSurfaceVariant),
            title: Text('生效日期：${dateKey(_targetEffectiveDate)}'),
            subtitle: Text(
              _targetEffectiveDate.isAfter(dateOnly(DateTime.now()))
                  ? '未来生效，不影响当前目标'
                  : '当天生效',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _pickTargetEffectiveDate,
          ),
          const SizedBox(height: 20),

          // 提醒
          _groupTitle('提醒', scheme),
          const SizedBox(height: 8),
          if (_reminders.isEmpty)
            Text(
              '未设置提醒时间',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          for (var i = 0; i < _reminders.length; i++) ...[
            _reminderRow(i, scheme),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('reminder-add-button'),
              onPressed: _addReminder,
              icon: const Icon(Icons.add_alarm),
              label: const Text('添加提醒时间'),
            ),
          ),
          const SizedBox(height: 12),

          // 提醒提示音
          _groupTitle('提醒提示音', scheme),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.music_note, color: scheme.onSurfaceVariant),
            title: Text(_reminderSoundName ?? '系统默认'),
            subtitle: Text(
              _reminderSoundSubtitle(),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  key: const ValueKey('reminder-sound-preview-button'),
                  onPressed: _previewReminderSound,
                  child: const Text('试听'),
                ),
                TextButton(
                  key: const ValueKey('reminder-sound-button'),
                  onPressed: _pickReminderSound,
                  child: const Text('选择'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '系统默认、静音与指定声音可明确区分；试听不会创建提醒。\n通知形式：若选择静音，将不会播放声音，部分手机也不会弹出明显横幅；如需明显提醒，请选择有声音的通知。',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Text(
            '声音重复次数',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              for (final c in [1, 2, 3])
                ChoiceChip(
                  label: Text('$c次'),
                  selected: _reminderSoundRepeatCount == c,
                  onSelected: (_) =>
                      setState(() => _reminderSoundRepeatCount = c),
                ),
            ],
          ),
          const SizedBox(height: 20),

          // 打卡体验
          _groupTitle('打卡体验', scheme),
          const SizedBox(height: 8),
          _sectionLabel('打卡前详情', scheme),
          SwitchListTile(
            key: const ValueKey('precheck-switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('打卡前显示详情'),
            subtitle: const Text('打卡前会先展示这段内容，确认后再完成打卡'),
            value: _precheckEnabled,
            onChanged: (value) => setState(() => _precheckEnabled = value),
          ),
          if (_precheckEnabled) ...[
            TextField(
              key: const ValueKey('precheck-field'),
              controller: _precheckController,
              minLines: 3,
              maxLines: 6,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: tr('详情内容'),
                hintText: tr('打卡前会先展示这段内容，确认后再完成打卡'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _sectionLabel('打卡后日志', scheme),
          SwitchListTile(
            key: const ValueKey('post-note-switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('打卡完成后填写日志'),
            subtitle: const Text('打卡成功后会弹出日志输入框，可跳过'),
            value: _postNoteEnabled,
            onChanged: (value) => setState(() => _postNoteEnabled = value),
          ),
          const SizedBox(height: 12),
          _sectionLabel('鼓励语', scheme),
          SwitchListTile(
            key: const ValueKey('encouragement-switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('显示鼓励语'),
            subtitle: const Text('打卡成功、已完成卡片和完成详情时显示'),
            value: _encouragementEnabled,
            onChanged: (value) {
              setState(() {
                _encouragementEnabled = value;
                if (value && _encouragementController.text.trim().isEmpty) {
                  _encouragementController.text = kDefaultEncouragement;
                }
              });
            },
          ),
          if (_encouragementEnabled)
            TextField(
              key: const ValueKey('encouragement-field'),
              controller: _encouragementController,
              maxLines: 1,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: tr('鼓励语（必填）'),
                hintText: kDefaultEncouragement,
              ),
            ),
          const SizedBox(height: 16),

          // 备注
          _groupTitle('备注', scheme),
          const SizedBox(height: 8),
          TextField(
            controller: _noteController,
            maxLines: 2,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: tr('备注（可选）'),
              hintText: tr('提醒自己为什么要坚持'),
            ),
          ),
          if (_isEditing) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _openHistory,
              icon: const Icon(Icons.history),
              label: const Text('历史打卡'),
            ),
          ],
          const SizedBox(height: 24),
          if (_isEditing) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _archiveHabit,
                    child: const Text('归档'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: _confirmDelete,
                    child: const Text('删除'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          FilledButton(
            onPressed: _save,
            child: Text(_isEditing ? '保存' : '创建习惯'),
          ),
        ],
      ),
    );
  }

  Widget _groupTitle(String text, ColorScheme scheme) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: scheme.primary,
          ),
        ),
      );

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
    if (_scheduleType == 'weekdays' && _weekdays.isEmpty) return '未选择日期';
    final draft = Habit(
      id: 'preview',
      name: '',
      iconCodePoint: _icon.codePoint,
      colorValue: _color.toARGB32(),
      weekdays: _weekdays.isEmpty
          ? [1, 2, 3, 4, 5, 6, 7]
          : (_weekdays.toList()..sort()),
      createdAtMs: 0,
      updatedAtMs: 0,
      scheduleType: _scheduleType,
      intervalDays: _scheduleType == 'interval'
          ? int.tryParse(_intervalController.text.trim())
          : null,
      startDate: _scheduleType == 'interval' ? _startDate : null,
      endDate: _scheduleType == 'interval' ? _endDate : null,
    );
    return draft.scheduleLabel;
  }

  Widget _scheduleModeSelector() {
    return Wrap(
      spacing: 8,
      children: [
        ChoiceChip(
          key: const ValueKey('schedule-mode-weekdays'),
          label: const Text('按星期'),
          selected: _scheduleType == 'weekdays',
          onSelected: (_) => _switchScheduleType('weekdays'),
        ),
        ChoiceChip(
          key: const ValueKey('schedule-mode-interval'),
          label: const Text('每隔 N 天'),
          selected: _scheduleType == 'interval',
          onSelected: (_) => _switchScheduleType('interval'),
        ),
      ],
    );
  }

  void _switchScheduleType(String type) {
    if (_scheduleType == type) return;
    setState(() {
      _scheduleType = type;
      if (type == 'interval') {
        _startDate ??= dateKey(dateOnly(DateTime.now()));
        if (int.tryParse(_intervalController.text.trim()) == null) {
          _intervalController.text = '2';
        }
      }
    });
  }

  Widget _intervalEditor(ColorScheme scheme) {
    final n = int.tryParse(_intervalController.text.trim());
    return Column(
      key: const ValueKey('interval-editor'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('每隔'),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              child: TextField(
                key: const ValueKey('interval-days-field'),
                controller: _intervalController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 3,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  counterText: '',
                  isDense: true,
                  hintText: '2-365',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            const Text('天'),
            const Spacer(),
            IconButton(
              tooltip: tr('减少一天'),
              onPressed: () => _stepInterval(-1),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            IconButton(
              tooltip: tr('增加一天'),
              onPressed: () => _stepInterval(1),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        ListTile(
          key: const ValueKey('start-date-row'),
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.event, color: scheme.onSurfaceVariant),
          title: Text('开始日期：${_startDate ?? '未设置'}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickStartDate,
        ),
        ListTile(
          key: const ValueKey('end-date-row'),
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.event_busy, color: scheme.onSurfaceVariant),
          title: Text('结束日期：${_endDate ?? '不设置'}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_endDate != null)
                IconButton(
                  key: const ValueKey('clear-end-date'),
                  tooltip: tr('清除结束日期'),
                  onPressed: () => setState(() => _endDate = null),
                  icon: const Icon(Icons.close),
                ),
              const Icon(Icons.chevron_right),
            ],
          ),
          onTap: _pickEndDate,
        ),
        const SizedBox(height: 4),
        Text(
          _intervalPreviewText(n),
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  void _stepInterval(int delta) {
    final current = int.tryParse(_intervalController.text.trim()) ?? 2;
    final next = (current + delta).clamp(2, 365);
    setState(() {
      _intervalController.text = next.toString();
    });
  }

  String _intervalPreviewText(int? n) {
    final start = _startDate;
    final end = _endDate;
    if (start == null) return '请选择开始日期';
    final days = n == null ? '?' : '$n';
    return '从 $start 起，每 $days 天一次；${end == null ? '不设结束日期' : '至 $end 结束'}';
  }

  Future<void> _pickStartDate() async {
    final initial = _startDate != null && isValidDateKey(_startDate!)
        ? parseDateKey(_startDate!)
        : dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: tr('选择开始日期'),
    );
    if (picked == null || !mounted) return;
    setState(() => _startDate = dateKey(picked));
  }

  Future<void> _pickEndDate() async {
    final start = _startDate != null && isValidDateKey(_startDate!)
        ? parseDateKey(_startDate!)
        : dateOnly(DateTime.now());
    var initial = _endDate != null && isValidDateKey(_endDate!)
        ? parseDateKey(_endDate!)
        : start;
    if (initial.isBefore(start)) initial = start;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: start,
      lastDate: DateTime(2100, 12, 31),
      helpText: tr('选择结束日期'),
    );
    if (picked == null || !mounted) return;
    setState(() => _endDate = dateKey(picked));
  }

  Future<void> _pickTargetEffectiveDate() async {
    final initial = _targetEffectiveDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: dateOnly(DateTime.now()),
      lastDate: DateTime(2100, 12, 31),
      helpText: tr('选择生效日期'),
    );
    if (picked == null || !mounted) return;
    setState(() => _targetEffectiveDate = dateOnly(picked));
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

  Widget _reminderRow(int index, ColorScheme scheme) {
    final entry = _reminders[index];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.alarm, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '提醒开始时间',
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                    TextButton(
                      onPressed: () => _editReminderTime(index),
                      child: Text(entry.time.isEmpty ? '设置时间' : entry.time),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('删除'),
                onPressed: () => setState(() => _reminders.removeAt(index)),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '提醒次数（间隔5分钟）',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              for (final c in [1, 2, 3])
                ChoiceChip(
                  label: Text('$c次'),
                  selected: entry.repeatCount == c,
                  onSelected: (_) => setState(() => entry.repeatCount = c),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editReminderTime(int index) async {
    final entry = _reminders[index];
    TimeOfDay initial = const TimeOfDay(hour: 8, minute: 0);
    if (entry.time.isNotEmpty) {
      final parts = entry.time.split(':');
      if (parts.length == 2) {
        initial = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 8,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      }
    }
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    setState(() {
      entry.time =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  void _addReminder() {
    setState(() {
      _reminders.add(
        _ReminderEntry(
          time: '',
          repeatCount: 1,
          soundRepeatCount: _reminderSoundRepeatCount,
        ),
      );
    });
  }

  String _reminderSoundSubtitle() {
    if (_reminderSoundUri == null) return '系统默认通知声音';
    if (isMuteReminderSoundUri(_reminderSoundUri)) return '静音（不播放声音）';
    return _reminderSoundUri!;
  }

  Future<void> _pickReminderSound() async {
    if (!mounted) return;
    final selection = await _reminderSoundService.pickNotificationSound(
      currentUri: _reminderSoundUri,
    );
    if (!mounted) return;
    // 用户取消：不改变原设置。
    if (selection == null) return;
    setState(() {
      _reminderSoundUri = selection.uri == null
          ? null
          : normalizeReminderSoundUri(selection.uri);
      _reminderSoundName = selection.name;
      // 保持系统默认语义：若选择器返回默认 URI，归一化为 null。
      if (_reminderSoundUri != null &&
          _reminderSoundUri!.trim().isEmpty == false &&
          _reminderSoundUri == 'content://settings/system/notification_sound') {
        _reminderSoundUri = null;
        _reminderSoundName = '系统默认';
      }
    });
  }

  Future<void> _previewReminderSound() async {
    if (!mounted) return;
    // 静音不播放。
    if (isMuteReminderSoundUri(_reminderSoundUri)) {
      _showMessage('静音不会播放声音');
      return;
    }
    // 先校验 URI，避免无效 URI 导致崩溃。
    final valid = await _reminderSoundService.validateSoundUri(_reminderSoundUri);
    if (!mounted) return;
    if (_reminderSoundUri != null && !valid) {
      _showMessage('声音不可用，已保留当前设置');
      return;
    }
    final ok = await _reminderSoundService.playPreview(_reminderSoundUri);
    if (!mounted) return;
    if (!ok) {
      _showMessage('试听失败，声音可能已失效');
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showMessage('请填写习惯名称');
      return;
    }
    final weekdays = _weekdays.toList()..sort();
    if (_scheduleType == 'weekdays' && weekdays.isEmpty) {
      _showMessage('至少选择一天');
      return;
    }
    int? intervalDays;
    String? startDate;
    String? endDate;
    if (_scheduleType == 'interval') {
      final n = int.tryParse(_intervalController.text.trim());
      if (n == null || n < 2 || n > 365) {
        _showMessage('周期天数需在 2–365 之间；每天请选择按星期');
        return;
      }
      if (_startDate == null || !isValidDateKey(_startDate!)) {
        _showMessage('请选择开始日期');
        return;
      }
      if (_endDate != null) {
        if (!isValidDateKey(_endDate!)) {
          _showMessage('结束日期不正确');
          return;
        }
        if (_endDate!.compareTo(_startDate!) < 0) {
          _showMessage('结束日期不能早于开始日期');
          return;
        }
      }
      intervalDays = n;
      startDate = _startDate;
      endDate = _endDate;
    }

    // 目标次数校验
    if (_dailyTarget < 1 || _dailyTarget > 99) {
      _showMessage('每日目标次数需在 1–99 之间');
      return;
    }

    // 鼓励语校验
    if (_encouragementEnabled && _encouragementController.text.trim().isEmpty) {
      _showMessage('开启鼓励语时必须填写内容');
      return;
    }
    if (_precheckEnabled && _precheckController.text.trim().isEmpty) {
      _showMessage('开启打卡前详情时必须填写内容');
      return;
    }

    final effectiveWeekdays =
        weekdays.isEmpty ? [1, 2, 3, 4, 5, 6, 7] : weekdays;
    final scheduleType = _scheduleType;
    final effectiveIntervalDays =
        scheduleType == 'interval' ? intervalDays : null;
    final effectiveStartDate = scheduleType == 'interval' ? startDate : null;
    final effectiveEndDate = scheduleType == 'interval' ? endDate : null;

    // 提醒时间 JSON
    final reminderTimesJson = jsonEncode(
      _reminders
          .where((e) => e.time.isNotEmpty)
          .map(
            (e) => {
              'time': e.time,
              'repeatCount': e.repeatCount,
              'soundRepeatCount': _reminderSoundRepeatCount,
            },
          )
          .toList(),
    );
    final reminder = _reminders.isEmpty
        ? ''
        : (_reminders.first.time.isNotEmpty ? _reminders.first.time : '');

    // 带提醒的习惯：精确闹钟权限不可用时明确提示用户。
    if (!await _confirmExactAlarmForReminder()) return;
    if (!mounted) return;

    final repo = context.read<HabitRepository>();
    final existing = widget.habit;
    var scheduleChanged = false;
    if (existing != null) {
      final oldWeekdays = existing.weekdays.toList()..sort();
      scheduleChanged = existing.scheduleType != scheduleType ||
          existing.intervalDays != effectiveIntervalDays ||
          existing.startDate != effectiveStartDate ||
          existing.endDate != effectiveEndDate ||
          !listEquals(oldWeekdays, effectiveWeekdays);
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (existing == null) {
        await repo.addHabit(
          name: name,
          icon: _icon,
          color: _color,
          weekdays: effectiveWeekdays,
          reminder: reminder,
          note: _noteController.text.trim(),
          scheduleType: scheduleType,
          intervalDays: effectiveIntervalDays,
          startDate: effectiveStartDate,
          endDate: effectiveEndDate,
          categoryId: _timePeriod != null ? null : _categoryId,
          timePeriod: _timePeriod,
          precheckEnabled: _precheckEnabled,
          precheckContent: _precheckController.text.trim(),
          postNoteEnabled: _postNoteEnabled,
          encouragementEnabled: _encouragementEnabled,
          encouragementText: _encouragementController.text.trim(),
          reminderTimes: reminderTimesJson,
          reminderSoundUri: _reminderSoundUri,
          reminderSoundName: _reminderSoundName,
          dailyTarget: _dailyTarget,
          targetEffectiveDate: _targetEffectiveDate,
        );
      } else {
        final targetChanged = _dailyTarget != _initialTarget ||
            dateKey(_targetEffectiveDate) != _initialEffectiveDate;
        await repo.updateHabit(
          existing.copyWith(
            name: name,
            iconCodePoint: _icon.codePoint,
            colorValue: _color.toARGB32(),
            weekdays: effectiveWeekdays,
            reminder: reminder,
            note: _noteController.text.trim(),
            scheduleType: scheduleType,
            intervalDays: effectiveIntervalDays,
            startDate: effectiveStartDate,
            endDate: effectiveEndDate,
            categoryId: _timePeriod != null ? null : _categoryId,
            timePeriod: _timePeriod,
            precheckEnabled: _precheckEnabled,
            precheckContent: _precheckController.text.trim(),
            postNoteEnabled: _postNoteEnabled,
            encouragementEnabled: _encouragementEnabled,
            encouragementText: _encouragementController.text.trim(),
            reminderTimes: reminderTimesJson,
            reminderSoundUri: _reminderSoundUri,
            reminderSoundName: _reminderSoundName,
          ),
          dailyTarget: targetChanged ? _dailyTarget : null,
          targetEffectiveDate: targetChanged ? _targetEffectiveDate : null,
        );
      }
    } on FormatException catch (e) {
      if (mounted) _showMessage(e.message);
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    if (scheduleChanged) {
      messenger.showSnackBar(const SnackBar(
        content: Text('周期已更新；历史打卡已保留，完成率与连续天数将按新周期重新计算。'),
      ));
    }
  }

  /// 保存带提醒的习惯前检查精确闹钟权限；不可用时提示并可前往开启。
  /// 平台不支持或查询失败时不阻断保存。
  Future<bool> _confirmExactAlarmForReminder() async {
    final hasReminder = _reminders.any((e) => e.time.isNotEmpty);
    if (!hasReminder) return true;
    const service = ReminderSchedulerService();
    try {
      final exact = await service.getExactAlarmStatus();
      if (!mounted) return true;
      if (exact.status != ExactAlarmStatus.denied) return true;
      final go = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const ValueKey('exact-alarm-reminder-dialog'),
          title: const Text('精确闹钟权限未开启'),
          content: const Text(
            '未开启精确闹钟权限时，定时提醒可能延迟。请在系统设置中允许“至千里”设置精确闹钟。',
          ),
          actions: [
            TextButton(
              key: const ValueKey('exact-alarm-later'),
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('暂不开启'),
            ),
            FilledButton(
              key: const ValueKey('exact-alarm-open'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('去开启'),
            ),
          ],
        ),
      );
      if (go == true) {
        await service.openExactAlarmSettings();
      }
      return mounted;
    } catch (_) {
      return true;
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _archiveHabit() async {
    final habit = widget.habit;
    if (habit == null) return;
    final repo = context.read<HabitRepository>();
    await repo.archiveHabit(habit.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已归档「${habit.name}」'),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () {
            repo.archiveHabit(habit.id, archived: false);
          },
        ),
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final habit = widget.habit!;
    final confirmed = await confirmDeleteHabit(context, habit);
    if (!confirmed || !mounted) return;
    await context.read<HabitRepository>().deleteHabit(habit.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Widget _categorySelector(ColorScheme scheme) {
    final categories = context.watch<HabitRepository>().activeCategories;
    final selected = _timePeriod != null
        ? null
        : (_categoryId != null && categories.any((c) => c.id == _categoryId)
            ? _categoryId
            : null);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          key: const ValueKey('category-uncategorized'),
          label: const Text('未分类'),
          selected: _timePeriod == null && selected == null,
          onSelected: (_) => setState(() {
            _categoryId = null;
            _timePeriod = null;
          }),
        ),
        ChoiceChip(
          key: const ValueKey('category-time-period'),
          label: const Text('时间段'),
          selected: _timePeriod != null,
          onSelected: (_) => setState(() {
            _categoryId = null;
            _timePeriod ??= kHabitTimePeriods.first;
          }),
        ),
        for (final category in categories)
          ChoiceChip(
            label: Text(category.name),
            selected: selected == category.id,
            onSelected: (_) => setState(() {
              _categoryId = category.id;
              _timePeriod = null;
            }),
          ),
        ActionChip(
          avatar: Icon(Icons.settings_outlined,
              size: 18, color: scheme.onSurfaceVariant),
          label: const Text('管理分类'),
          onPressed: _manageCategories,
        ),
      ],
    );
  }

  Widget _timePeriodSelector(ColorScheme scheme) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final period in kHabitTimePeriods)
          ChoiceChip(
            key: ValueKey('time-period-$period'),
            label: Text(habitTimePeriodLabel(period)),
            selected: _timePeriod == period,
            onSelected: (_) => setState(() => _timePeriod = period),
          ),
      ],
    );
  }

  Future<void> _manageCategories() async {
    final repo = context.read<HabitRepository>();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CategoriesPage()),
    );
    if (!mounted) return;
    setState(() {
      if (_categoryId != null &&
          !repo.activeCategories.any((c) => c.id == _categoryId)) {
        _categoryId = null;
      }
    });
  }

  Widget _iconSelector(ColorScheme scheme) {
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: _color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(_icon, color: _color, size: 28),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          key: const ValueKey('icon-picker-button'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: _pickIcon,
          icon: const Icon(Icons.grid_view_rounded),
          label: const Text('更换图标'),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '共 ${kHabitIcons.length} 个图标可选',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickIcon() async {
    final selected = await showModalBottomSheet<IconData>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _IconPickerSheet(current: _icon, color: _color),
    );
    if (selected != null && mounted) {
      setState(() => _icon = selected);
    }
  }

  Future<void> _openHistory() async {
    final habit = widget.habit;
    if (habit == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => HistoryPage(habitId: habit.id)),
    );
  }
}

class _IconPickerSheet extends StatelessWidget {
  const _IconPickerSheet({required this.current, required this.color});

  final IconData current;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final groups = kHabitIconGroups;
    var initialIndex = 0;
    for (var i = 0; i < groups.length; i++) {
      if (groups[i].icons.any((icon) => icon.codePoint == current.codePoint)) {
        initialIndex = i;
        break;
      }
    }
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.65,
      child: DefaultTabController(
        length: groups.length,
        initialIndex: initialIndex,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(current, color: color, size: 24),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    '选择图标',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            ),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final group in groups) Tab(text: group.name)],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final group in groups)
                    GridView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 6,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                      ),
                      itemCount: group.icons.length,
                      itemBuilder: (_, index) {
                        final icon = group.icons[index];
                        return _IconOption(
                          key: ValueKey('icon-${icon.codePoint}'),
                          icon: icon,
                          selected: icon.codePoint == current.codePoint,
                          color: color,
                          onTap: () => Navigator.pop(context, icon),
                        );
                      },
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F6FB),
                border: Border(
                  top: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    '预览',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(current, color: color, size: 24),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconOption extends StatelessWidget {
  const _IconOption({
    super.key,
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
