import 'dart:async';

import 'package:flutter/widgets.dart';

import '../services/reminder_plan.dart';
import '../services/reminder_scheduler_service.dart';
import '../state/habit_repository.dart';

/// 把仓储状态变化同步给原生提醒调度器。
///
/// - 仓储每次通知（新建/编辑/归档/删除/恢复/打卡/撤销/备份恢复）后重推配置快照。
/// - 应用回到前台时重推一次，覆盖日期变化、权限变化等外部状态变化。
/// - 多次连续变化合并为一次串行同步，避免并发覆盖。
class ReminderSyncCoordinator with WidgetsBindingObserver {
  ReminderSyncCoordinator(
    this._repo, {
    ReminderSchedulerService? service,
    DateTime Function()? now,
  })  : _service = service ?? const ReminderSchedulerService(),
        _now = now ?? DateTime.now;

  final HabitRepository _repo;
  final ReminderSchedulerService _service;
  final DateTime Function() _now;

  bool _started = false;
  bool _disposed = false;
  bool _dirty = false;
  Future<void>? _inFlight;

  /// 最近一次同步结果；null 表示尚未同步完成。
  ReminderSyncResult? lastResult;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _repo.addListener(_onRepoChanged);
    await syncNow();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_started) {
      WidgetsBinding.instance.removeObserver(this);
      _repo.removeListener(_onRepoChanged);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncNow());
    }
  }

  void _onRepoChanged() {
    if (_disposed) return;
    unawaited(syncNow());
  }

  /// 立即按当前仓储状态推送一次提醒配置；并发调用会排队合并。
  Future<void> syncNow() {
    if (_disposed) return Future.value();
    final inFlight = _inFlight;
    if (inFlight != null) {
      _dirty = true;
      return inFlight;
    }
    final future = _run().whenComplete(() {
      _inFlight = null;
      if (_dirty && !_disposed) {
        _dirty = false;
        unawaited(syncNow());
      }
    });
    _inFlight = future;
    return future;
  }

  Future<void> _run() async {
    if (!_repo.loaded) return;
    final today = _now();
    final json = ReminderPlan.buildJson(
      habits: _repo.activeHabits,
      targetReachedToday: (habit) => _repo.isChecked(habit, today),
    );
    final result = await _service.syncConfigs(json);
    lastResult = result;
  }
}
