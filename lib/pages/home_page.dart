import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../db/habit_dao.dart' show CheckInResult;
import '../l10n/app_localizations.dart';
import '../l10n/l10n_text.dart';
import '../models/habit.dart';
import '../services/reminder_scheduler_service.dart';
import '../services/sound_service.dart';
import '../state/habit_repository.dart';
import '../utils/date_utils.dart';
import '../widgets/checkin_celebration.dart';
import '../widgets/checkin_sheets.dart';
import '../widgets/confirm_dialogs.dart';
import '../widgets/swipe_action_tile.dart';
import 'habit_edit_page.dart';
import 'precheck_page.dart';
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.soundPlayer});

  final SoundPlayer? soundPlayer;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _NavItem {
  const _NavItem({required this.id, required this.label, required this.count});
  final String id;
  final String label;
  final int count;
}

class _HomePageState extends State<HomePage> {
  DateTime _selectedDay = dateOnly(DateTime.now());
  String? _filter;
  String? _openSwipeHabitId;
  bool _checkingIn = false;
  int? _celebrationCount;
  int? _celebrationTarget;
  String? _celebrationEncouragement;
  bool _showCompleted = false;
  bool _showDeleted = false;
  String _selectedNav = 'pending';
  final Set<String> _collapsed = <String>{};
  String? _highlightHabitId;
  Timer? _highlightTimer;
  late final SoundPlayer _soundPlayer;
  late final bool _ownsSoundPlayer;

  @override
  void initState() {
    super.initState();
    _ownsSoundPlayer = widget.soundPlayer == null;
    _soundPlayer = widget.soundPlayer ?? AudioplayersSoundPlayer();
    ReminderSchedulerService.pendingHabitId.addListener(_onReminderTapChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumePendingReminderTap());
  }

  @override
  void dispose() {
    ReminderSchedulerService.pendingHabitId.removeListener(_onReminderTapChanged);
    _highlightTimer?.cancel();
    if (_ownsSoundPlayer) {
      unawaited(_soundPlayer.dispose());
    }
    super.dispose();
  }

  void _onReminderTapChanged() {
    _consumePendingReminderTap();
  }

  /// 处理通知点击：切回今天，定位并高亮对应习惯（不自动打卡）。
  void _consumePendingReminderTap() {
    final habitId = ReminderSchedulerService.pendingHabitId.value;
    if (habitId == null || !mounted) return;
    ReminderSchedulerService.pendingHabitId.value = null;
    _openHabitFromReminder(habitId);
  }

  void _openHabitFromReminder(String habitId) {
    final repo = context.read<HabitRepository>();
    Habit? target;
    for (final h in repo.visibleHabits) {
      if (h.id == habitId) {
        target = h;
        break;
      }
    }
    if (target == null) {
      _snack('未找到对应的习惯');
      return;
    }
    if (target.archived) {
      _snack('「${target.name}」已归档');
      return;
    }
    final habit = target;
    final today = dateOnly(DateTime.now());
    final done = repo.isChecked(habit, today);
    setState(() {
      _openSwipeHabitId = null;
      _selectedDay = today;
      _showDeleted = false;
      _filter = null;
      _collapsed.clear();
      _selectedNav = done ? 'completed' : 'pending';
      _showCompleted = done;
      _highlightHabitId = habit.id;
    });
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _highlightHabitId = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cardContext =
          GlobalObjectKey('reminder-habit-${habit.id}').currentContext;
      if (cardContext != null) {
        Scrollable.ensureVisible(
          cardContext,
          duration: const Duration(milliseconds: 300),
          alignment: 0.3,
        );
      }
      if (mounted) {
        _snack(done ? '已完成：${habit.name}' : '今日提醒：${habit.name}');
      }
    });
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _showCelebration({
    required int count,
    required int target,
    String? encouragement,
  }) {
    if (!mounted) return;
    setState(() {
      _celebrationCount = count;
      _celebrationTarget = target;
      _celebrationEncouragement = encouragement;
    });
  }

  void _clearCelebration() {
    if (!mounted) return;
    setState(() {
      _celebrationCount = null;
      _celebrationTarget = null;
      _celebrationEncouragement = null;
    });
  }

  Future<void> _handlePendingTap(Habit habit) async {
    if (_checkingIn) return;
    if (_openSwipeHabitId != null) {
      setState(() => _openSwipeHabitId = null);
      return;
    }
    final today = dateOnly(DateTime.now());
    if (_selectedDay.isAfter(today)) {
      _snack('未来日期不能打卡');
      return;
    }
    setState(() => _checkingIn = true);
    try {
      final repo = context.read<HabitRepository>();
      if (habit.precheckEnabled) {
        final proceed = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => PrecheckPage(habit: habit, day: _selectedDay),
          ),
        );
        if (proceed != true || !mounted) return;
      } else if (habit.encouragementEnabled &&
          habit.encouragementText.trim().isNotEmpty) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            content: Text(habit.encouragementText),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('确认打卡'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
      CheckInResult result;
      try {
        result = await repo.checkIn(habit, _selectedDay);
      } catch (_) {
        _snack('打卡失败，请重试');
        return;
      }
      if (result.alreadyChecked) {
        _snack('今日已打卡');
        return;
      }
      if (repo.soundEnabled) {
        unawaited(_soundPlayer.playSound(repo.checkInSoundId));
      }
      final count = repo.checkInCount(habit, _selectedDay);
      final target = repo.targetFor(habit, _selectedDay);
      final encouragement =
          habit.encouragementEnabled && habit.encouragementText.trim().isNotEmpty
              ? habit.encouragementText
              : null;
      if (habit.postNoteEnabled) {
        if (!mounted) return;
        final note = await showPostNoteSheet(
          context,
          habit: habit,
          day: _selectedDay,
          initialNote: result.checkIn.note,
        );
        if (note != null) {
          try {
            await repo.updateCheckInNoteById(
              result.checkIn.id,
              note,
              habit: habit,
              day: _selectedDay,
            );
          } catch (_) {
            _snack('保存失败，请重试');
          }
        }
        // 日志弹层已展示过鼓励语，这里只弹小红花，避免重复显示。
        if (mounted) {
          _showCelebration(
            count: count,
            target: target,
            encouragement: null,
          );
        }
      } else {
        if (mounted) {
          _showCelebration(
            count: count,
            target: target,
            encouragement: encouragement,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _checkingIn = false);
    }
  }

  Future<void> _openCompletedDetail(Habit habit, CheckIn checkIn) async {
    if (_openSwipeHabitId != null) {
      setState(() => _openSwipeHabitId = null);
      return;
    }
    final repo = context.read<HabitRepository>();
    final undone = await showCompletionDetail(
      context,
      repo: repo,
      habit: habit,
      day: _selectedDay,
      checkIn: checkIn,
      allowUndo: true,
    );
    if (undone && mounted) {
      setState(() {
        _selectedNav = 'pending';
        _showCompleted = false;
        _showDeleted = false;
      });
    }
  }

  Future<void> _editHabit(Habit habit) async {
    setState(() => _openSwipeHabitId = null);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => HabitEditPage(habit: habit)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _archiveHabit(Habit habit) async {
    final repo = context.read<HabitRepository>();
    await repo.archiveHabit(habit.id);
    if (!mounted) return;
    setState(() => _openSwipeHabitId = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已归档「${habit.name}」，可在 设置 → 已归档习惯 中恢复'),
        action: SnackBarAction(
          label: tr('撤销'),
          onPressed: () {
            repo.archiveHabit(habit.id, archived: false);
          },
        ),
      ),
    );
  }

  Future<void> _deleteHabit(Habit habit) async {
    final confirmed = await confirmDeleteHabit(context, habit);
    if (!confirmed || !mounted) return;
    await context.read<HabitRepository>().deleteHabit(habit.id);
    if (!mounted) return;
    setState(() => _openSwipeHabitId = null);
    _snack('已删除，可在「已删除」中恢复');
  }

  Future<void> _restoreDeletedHabit(Habit habit) async {
    try {
      await context.read<HabitRepository>().restoreHabit(habit.id);
      if (!mounted) return;
      setState(() {
        _openSwipeHabitId = null;
        _showDeleted = false;
        _selectedNav = 'all';
        _filter = null;
        _showCompleted = true;
      });
      _snack('已恢复');
    } catch (_) {
      if (!mounted) return;
      _snack('恢复失败，请重试');
    }
  }

  Future<void> _permanentDeleteHabit(Habit habit) async {
    final first = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('永久删除「${habit.name}」？'),
        content: const Text('永久删除后无法恢复，关联打卡记录与日志也将一并删除。'),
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
    if (first != true || !mounted) return;
    final second = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('再次确认删除'),
        content: Text('此操作不可恢复。确定永久删除「${habit.name}」？'),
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
    if (second != true || !mounted) return;
    await context.read<HabitRepository>().permanentlyDeleteHabit(habit.id);
    if (!mounted) return;
    setState(() => _openSwipeHabitId = null);
    _snack('已永久删除');
  }

  void _showHabitActions(Habit habit) {
    setState(() => _openSwipeHabitId = null);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑'),
              onTap: () {
                Navigator.pop(sheetContext);
                _editHabit(habit);
              },
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('归档'),
              onTap: () {
                Navigator.pop(sheetContext);
                _archiveHabit(habit);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              title: Text(
                '删除',
                style: TextStyle(
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _deleteHabit(habit);
              },
            ),
          ],
        ),
      ),
    );
  }

  List<SwipeAction> _habitActions(Habit habit) {
    final scheme = Theme.of(context).colorScheme;
    return [
      SwipeAction(
        label: '编辑',
        icon: Icons.edit_outlined,
        color: scheme.primary,
        onTap: () => _editHabit(habit),
      ),
      SwipeAction(
        label: '归档',
        icon: Icons.archive_outlined,
        color: Colors.orange,
        onTap: () => _archiveHabit(habit),
      ),
      SwipeAction(
        label: '删除',
        icon: Icons.delete_outline,
        color: scheme.error,
        onTap: () => _deleteHabit(habit),
      ),
    ];
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: tr('选择日期'),
    );
    if (picked != null) {
      setState(() {
        _selectedDay = dateOnly(picked);
        _openSwipeHabitId = null;
      });
    }
  }

  Future<void> _editHabitNew() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const HabitEditPage(),
      ),
    );
    if (mounted) setState(() {});
  }

  void _toggleCompletedVisibility() {
    setState(() => _showCompleted = !_showCompleted);
    _snack(_showCompleted ? '已显示已完成习惯' : '已隐藏已完成习惯');
  }

  Widget _navBar(
    HabitRepository repo,
    ColorScheme scheme,
    List<Habit> scheduledAll,
  ) {
    final categories = repo.activeCategories;
    final deletedCount = repo.deletedHabits.length;
    final items = <_NavItem>[
      _NavItem(
        id: 'pending',
        label: '待完成',
        count: scheduledAll.where((h) => !repo.isChecked(h, _selectedDay)).length,
      ),
      _NavItem(id: 'all', label: '全部', count: scheduledAll.length),
      _NavItem(
        id: 'uncategorized',
        label: '未分类',
        count: scheduledAll
            .where((h) => h.categoryId == null && h.timePeriod == null)
            .length,
      ),
      _NavItem(
        id: 'timeperiod',
        label: '时间段',
        count: scheduledAll.where((h) => h.timePeriod != null).length,
      ),
      for (final c in categories)
        _NavItem(
          id: c.id,
          label: c.name,
          count: scheduledAll.where((h) => h.categoryId == c.id).length,
        ),
      _NavItem(
        id: 'completed',
        label: '已完成',
        count: scheduledAll.where((h) => repo.isChecked(h, _selectedDay)).length,
      ),
      _NavItem(id: 'deleted', label: '已删除', count: deletedCount),
    ];

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemBuilder: (_, index) {
          final item = items[index];
          final isSelected = item.id == 'deleted'
              ? _showDeleted
              : (!_showDeleted && _selectedNav == item.id);
          return ChoiceChip(
            label: Text(item.label),
            selected: isSelected,
            onSelected: (_) {
              setState(() {
                _openSwipeHabitId = null;
                if (item.id == 'deleted') {
                  _showDeleted = true;
                  _selectedNav = 'deleted';
                } else {
                  _showDeleted = false;
                  _selectedNav = item.id;
                  if (item.id == 'pending') {
                    _showCompleted = false;
                  } else if (item.id == 'completed') {
                    _showCompleted = true;
                    _filter = null;
                  } else if (item.id == 'all') {
                    _filter = null;
                  } else if (item.id == 'uncategorized') {
                    _filter = 'uncategorized';
                  } else if (item.id == 'timeperiod') {
                    _filter = 'timeperiod';
                  } else {
                    _filter = item.id;
                  }
                }
              });
            },
          );
        },
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemCount: items.length,
      ),
    );
  }

  Widget _deletedList(HabitRepository repo) {
    final deleted = repo.deletedHabits;
    if (deleted.isEmpty) {
      return const Center(child: Text('回收站为空'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
      children: [
        for (final habit in deleted)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(habit.icon, color: habit.color),
              title: Text(habit.name),
              subtitle: Text('删除于 ${habit.deletedAtMs ?? 0}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => _restoreDeletedHabit(habit),
                    child: const Text('恢复'),
                  ),
                  TextButton(
                    onPressed: () => _permanentDeleteHabit(habit),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: const Text('永久删除'),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }


  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final scheme = Theme.of(context).colorScheme;
    final today = dateOnly(DateTime.now());
    final categories = repo.activeCategories;
    final scheduledAll = repo.activeHabits
        .where((h) => h.isScheduledOn(_selectedDay))
        .toList();
    final scheduled = _filter == null
        ? scheduledAll
        : scheduledAll.where((h) {
            if (_filter == 'uncategorized') {
              return h.categoryId == null && h.timePeriod == null;
            }
            if (_filter == 'timeperiod') return h.timePeriod != null;
            return h.categoryId == _filter;
          }).toList();
    final doneCount = scheduled
        .where((h) => repo.isChecked(h, _selectedDay))
        .length;

    // Group scheduled habits by category.
    final grouped = <String?, List<Habit>>{};
    for (final h in scheduledAll) {
      grouped.putIfAbsent(_habitGroupKey(h), () => []).add(h);
    }

    // 当前页签实际可见的习惯：已完成页只看已完成；否则按是否显示已完成过滤。
    List<Habit> visibleHabits(List<Habit> habits) => habits.where((h) {
          if (_selectedNav == 'completed') {
            return repo.isChecked(h, _selectedDay);
          }
          if (_showCompleted) return true;
          return !repo.isChecked(h, _selectedDay);
        }).toList();

    // 待完成页按时间段/提醒时间从早到晚排序习惯和分组。
    final sortByTime = _selectedNav == 'pending' && !_showDeleted;
    final sections = <_HomeSection>[];
    for (final category in categories) {
      if (_filter != null && _filter != category.id) continue;
      final list = grouped[category.id];
      if (list == null || list.isEmpty) continue;
      final visible = visibleHabits(list);
      if (visible.isEmpty) continue;
      sections.add(_HomeSection(
        id: category.id,
        collapseKey: category.id,
        title: category.name,
        habits: visible,
      ));
    }
    if (_filter == null || _filter == 'timeperiod') {
      for (final period in kHabitTimePeriods) {
        final list = grouped['time:$period'];
        if (list == null || list.isEmpty) continue;
        final visible = visibleHabits(list);
        if (visible.isEmpty) continue;
        sections.add(_HomeSection(
          id: 'time:$period',
          collapseKey: '__time_${period}__',
          title: habitTimePeriodLabel(period),
          habits: visible,
        ));
      }
    }
    if (_filter == null || _filter == 'uncategorized') {
      final list = grouped[null];
      if (list != null && list.isNotEmpty) {
        final visible = visibleHabits(list);
        if (visible.isNotEmpty) {
          sections.add(_HomeSection(
            id: 'uncategorized',
            collapseKey: '__uncategorized__',
            title: '未分类',
            habits: visible,
          ));
        }
      }
    }
    if (sortByTime) {
      final originalOrder = <String, int>{
        for (var i = 0; i < sections.length; i++) sections[i].id: i,
      };
      for (final section in sections) {
        section.habits = [...section.habits]..sort(Habit.compareByTime);
      }
      sections.sort((a, b) {
        final ka = a.earliestMinutes;
        final kb = b.earliestMinutes;
        if (ka != kb) {
          if (ka == null) return 1;
          if (kb == null) return -1;
          return ka.compareTo(kb);
        }
        return originalOrder[a.id]!.compareTo(originalOrder[b.id]!);
      });
    }

    // 待完成页签与已删除列表不显示“隐藏已完成”开关：
    // 已完成习惯由「已完成」页签单独查看。
    final showCompletedToggle = !_showDeleted && _selectedNav != 'pending';
    final allDone = scheduled.isNotEmpty &&
        scheduled.every((h) => repo.isChecked(h, _selectedDay));

    return Scaffold(
      body: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
        onTap: () {
          if (_openSwipeHabitId != null) {
            setState(() => _openSwipeHabitId = null);
          }
        },
        child: SafeArea(
          child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: _Header(
                selectedDay: _selectedDay,
                today: today,
                done: doneCount,
                total: scheduled.length,
                onPickDate: _pickDate,
              ),
            ),
            // 单行横向导航栏。
            _navBar(repo, scheme, scheduledAll),
            if (showCompletedToggle || (!_showDeleted && allDone))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    if (showCompletedToggle) ...[
                      IconButton(
                        key: const ValueKey('show-completed-toggle'),
                        tooltip: tr(_showCompleted ? '隐藏已完成' : '显示已完成'),
                        onPressed: _toggleCompletedVisibility,
                        icon: Icon(
                          _showCompleted
                              ? Icons.visibility
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _showCompleted ? '显示已完成' : '隐藏已完成',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (!_showDeleted && allDone)
                      TextButton(
                        onPressed: () => setState(() {
                          _openSwipeHabitId = null;
                          _showDeleted = false;
                          _selectedNav = 'completed';
                          _showCompleted = true;
                          _filter = null;
                        }),
                        child: const Text('查看已完成'),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: (_) {
                  if (_openSwipeHabitId != null) {
                    setState(() => _openSwipeHabitId = null);
                  }
                  return false;
                },
                child: _showDeleted
                    ? _deletedList(repo)
                    : scheduledAll.isEmpty
                      ? _EmptyState(
                          icon: Icons.emoji_events_outlined,
                          title: '今天还没有安排习惯',
                          subtitle: '每天打卡，积累连续天数。点击下方按钮创建习惯。',
                          buttonLabel: '创建习惯',
                          onPressed: _editHabitNew,
                        )
                      : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
                      children: [
                        for (final section in sections) ...[
                          _CategorySection(
                            title: '${section.title} · ${section.habits.length}',
                            collapsed: _collapsed.contains(section.collapseKey),
                            onToggle: () => setState(() {
                              if (_collapsed.contains(section.collapseKey)) {
                                _collapsed.remove(section.collapseKey);
                              } else {
                                _collapsed.add(section.collapseKey);
                              }
                            }),
                            onAdd: () => _editHabitNew(),
                            child: _collapsed.contains(section.collapseKey)
                                ? null
                                : _HabitGrid(
                                    habits: section.habits,
                                    repo: repo,
                                    showCompleted: _showCompleted,
                                    completedOnly: _selectedNav == 'completed',
                                    selectedDay: _selectedDay,
                                    onTap: (h) {
                                      if (repo.isChecked(h, _selectedDay)) {
                                        final rec =
                                            repo.checkInFor(h, _selectedDay);
                                        if (rec != null) {
                                          _openCompletedDetail(h, rec);
                                        }
                                      } else {
                                        _handlePendingTap(h);
                                      }
                                    },
                                    onLongPress: _showHabitActions,
                                    openSwipeId: _openSwipeHabitId,
                                    onSwipeChanged: (id, open) {
                                      setState(() {
                                        if (open) {
                                          _openSwipeHabitId = id;
                                        } else if (_openSwipeHabitId == id) {
                                          _openSwipeHabitId = null;
                                        }
                                      });
                                    },
                                    highlightId: _highlightHabitId,
                                    actionsBuilder: _habitActions,
                                  ),
                          ),
                        ],
                        if (scheduled.isNotEmpty &&
                            scheduled.every(
                                (h) => repo.isChecked(h, _selectedDay)) &&
                            !_showCompleted) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Center(
                              child: Text(
                                '今天的习惯都完成了',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
            ),
          ],
        ),
      ),
      ),
        if (_celebrationCount != null)
          Positioned.fill(
            child: CheckinCelebration(
              count: _celebrationCount!,
              target: _celebrationTarget!,
              encouragement: _celebrationEncouragement,
              onDone: _clearCelebration,
            ),
          ),
      ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editHabitNew(),
        icon: const Icon(Icons.add),
        label: const Text('新习惯'),
      ),
    );
  }
}

/// 习惯所属分组：时间段习惯单独成组，其余按自定义分类，null 为未分类。
String? _habitGroupKey(Habit h) =>
    h.timePeriod != null ? 'time:${h.timePeriod}' : h.categoryId;

class _HomeSection {
  _HomeSection({
    required this.id,
    required this.collapseKey,
    required this.title,
    required this.habits,
  });

  final String id;
  final String collapseKey;
  final String title;
  List<Habit> habits;

  /// 分组内最早的时间排序值；全部未设置时间时为 null。
  int? get earliestMinutes {
    int? earliest;
    for (final habit in habits) {
      final minutes = habit.timeSortMinutes;
      if (minutes == null) continue;
      if (earliest == null || minutes < earliest) earliest = minutes;
    }
    return earliest;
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

class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.title,
    required this.collapsed,
    required this.onToggle,
    required this.onAdd,
    required this.child,
  });

  final String title;
  final bool collapsed;
  final VoidCallback onToggle;
  final VoidCallback onAdd;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: onToggle,
                  child: Row(
                    children: [
                      Icon(
                        collapsed
                            ? Icons.chevron_right
                            : Icons.expand_more,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, size: 20),
                onPressed: onAdd,
                tooltip: tr('新增习惯'),
              ),
            ],
          ),
          if (!collapsed && child != null) ...[
            const SizedBox(height: 8),
            child!,
          ],
        ],
      ),
    );
  }
}

class _HabitGrid extends StatelessWidget {
  const _HabitGrid({
    required this.habits,
    required this.repo,
    required this.showCompleted,
    this.completedOnly = false,
    required this.selectedDay,
    required this.onTap,
    required this.onLongPress,
    required this.openSwipeId,
    this.onSwipeChanged,
    this.highlightId,
    required this.actionsBuilder,
  });

  final List<Habit> habits;
  final HabitRepository repo;
  final bool showCompleted;
  final bool completedOnly;
  final DateTime selectedDay;
  final ValueChanged<Habit> onTap;
  final ValueChanged<Habit> onLongPress;
  final String? openSwipeId;
  final void Function(String habitId, bool open)? onSwipeChanged;
  final String? highlightId;
  final List<SwipeAction> Function(Habit) actionsBuilder;

  @override
  Widget build(BuildContext context) {
    final visible = habits.where((h) {
      if (completedOnly) return repo.isChecked(h, selectedDay);
      if (showCompleted) return true;
      return !repo.isChecked(h, selectedDay);
    }).toList();

    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 0.82,
      ),
      itemCount: visible.length,
      itemBuilder: (_, index) {
        final habit = visible[index];
        return SwipeActionTile(
          key: ValueKey('swipe-${habit.id}'),
          expanded: openSwipeId == habit.id,
          onExpandedChanged: (open) {
            onSwipeChanged?.call(habit.id, open);
          },
          actions: actionsBuilder(habit),
          child: _HabitGridCard(
            key: GlobalObjectKey('reminder-habit-${habit.id}'),
            habit: habit,
            repo: repo,
            selectedDay: selectedDay,
            highlighted: highlightId == habit.id,
            onTap: () => onTap(habit),
            onLongPress: () => onLongPress(habit),
          ),
        );
      },
    );
  }
}

class _HabitGridCard extends StatelessWidget {
  const _HabitGridCard({
    super.key,
    required this.habit,
    required this.repo,
    required this.selectedDay,
    this.highlighted = false,
    required this.onTap,
    required this.onLongPress,
  });

  final Habit habit;
  final HabitRepository repo;
  final DateTime selectedDay;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final color = habit.color;
    final scheme = Theme.of(context).colorScheme;
    final target = repo.targetFor(habit, selectedDay);
    final count = repo.checkInCount(habit, selectedDay);
    final completed = count >= target && target > 0;
    final record = repo.checkInFor(habit, selectedDay);
    final completedMs = record == null
        ? 0
        : (record.completedAtMs > 0
            ? record.completedAtMs
            : record.createdAtMs);
    final future = selectedDay.isAfter(dateOnly(DateTime.now()));

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: completed
              ? color.withValues(alpha: 0.10)
              : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlighted
                ? scheme.primary
                : completed
                    ? color.withValues(alpha: 0.45)
                    : const Color(0xFFEDECF5),
            width: highlighted ? 2 : 1,
          ),
        ),
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(habit.icon, color: color, size: 24),
                ),
                if (completed)
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              habit.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: completed ? color : scheme.onSurface,
                decoration:
                    completed ? TextDecoration.lineThrough : TextDecoration.none,
              ),
            ),
            if (completed) ...[
              if (habit.encouragementEnabled &&
                  habit.encouragementText.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  habit.encouragementText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 2),
              Text(
                '完成 ${clockLabel(completedMs)}',
                style: TextStyle(
                  fontSize: 10,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ] else ...[
              const SizedBox(height: 4),
              Text(
                '$count/$target',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: future
                      ? scheme.onSurfaceVariant
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: scheme.primary.withValues(alpha: 0.55)),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(140, 44)),
              onPressed: onPressed,
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
