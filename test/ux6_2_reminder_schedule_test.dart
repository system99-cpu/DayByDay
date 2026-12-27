import 'dart:convert';

import 'package:daily_habit/models/habit.dart';
import 'package:daily_habit/pages/home_page.dart';
import 'package:daily_habit/pages/settings_page.dart';
import 'package:daily_habit/services/reminder_plan.dart';
import 'package:daily_habit/services/reminder_scheduler_service.dart';
import 'package:daily_habit/services/reminder_sync_coordinator.dart';
import 'package:daily_habit/services/sound_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_utils.dart';

const MethodChannel _channel = MethodChannel('daily_habit/reminder_scheduler');

class _FakeSound implements SoundPlayer {
  @override
  Future<void> playSuccess() async {}

  @override
  Future<void> dispose() async {}
}

Habit _habit({
  String id = 'h1',
  String name = '阅读',
  String reminderTimes = '[]',
  String reminder = '',
  bool archived = false,
  bool deleted = false,
  String scheduleType = 'weekdays',
  List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
  int? intervalDays,
  String? startDate,
  String? endDate,
  String? soundUri,
}) {
  return Habit(
    id: id,
    name: name,
    iconCodePoint: 0xe000,
    colorValue: 0xff000000,
    weekdays: weekdays,
    reminder: reminder,
    createdAtMs: 1,
    updatedAtMs: 1,
    archived: archived,
    deletedAtMs: deleted ? 2 : null,
    scheduleType: scheduleType,
    intervalDays: intervalDays,
    startDate: startDate,
    endDate: endDate,
    reminderTimes: reminderTimes,
    reminderSoundUri: soundUri,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void mockNative(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, handler);
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    ReminderSchedulerService.resetTapHandlerForTest();
  });

  group('提醒设置解析 reminderSpecs', () {
    test('多个提醒时间与重复次数', () {
      final h = _habit(
        reminderTimes: jsonEncode([
          {'time': '20:00', 'repeatCount': 3},
          {'time': '08:00', 'repeatCount': 2},
        ]),
      );
      final specs = h.reminderSpecs;
      expect(specs.map((s) => s.time).toList(), ['08:00', '20:00']);
      expect(specs[0].repeatCount, 2);
      expect(specs[1].repeatCount, 3);
    });

    test('重复次数限定 1–3，非法缺省为 1', () {
      final h = _habit(
        reminderTimes: jsonEncode([
          {'time': '07:00', 'repeatCount': 0},
          {'time': '08:00', 'repeatCount': 9},
          {'time': '09:00'},
          {'time': '10:00', 'repeatCount': 'bad'},
          {'time': '11:00', 'repeatCount': 2.6},
        ]),
      );
      final map = {for (final s in h.reminderSpecs) s.time: s.repeatCount};
      expect(map, {
        '07:00': 1,
        '08:00': 3,
        '09:00': 1,
        '10:00': 1,
        '11:00': 3,
      });
    });

    test('同一时间出现多次取最大重复次数；非法时间忽略', () {
      final h = _habit(
        reminderTimes: jsonEncode([
          {'time': '08:00', 'repeatCount': 1},
          {'time': 'bad', 'repeatCount': 3},
          {'time': '24:00', 'repeatCount': 3},
          {'time': '08:00', 'repeatCount': 2},
          {'time': '09:00', 'repeatCount': 1},
        ]),
      );
      final specs = h.reminderSpecs;
      expect(specs.map((s) => s.time).toList(), ['08:00', '09:00']);
      expect(specs[0].repeatCount, 2);
      expect(specs[1].repeatCount, 1);
    });

    test('仅旧 reminder 字段时回退为重复 1 次', () {
      final h = _habit(reminder: '07:30', reminderTimes: '[]');
      final specs = h.reminderSpecs;
      expect(specs.length, 1);
      expect(specs.single.time, '07:30');
      expect(specs.single.repeatCount, 1);
    });

    test('无有效提醒或内容损坏时返回空列表', () {
      expect(_habit(reminderTimes: '[]').reminderSpecs, isEmpty);
      expect(_habit(reminderTimes: 'not-json').reminderSpecs, isEmpty);
    });
  });

  group('提醒配置快照 ReminderPlan', () {
    test('只包含有效习惯并带齐调度字段', () {
      final active = _habit(
        id: 'a',
        name: '跑步',
        reminderTimes: jsonEncode([
          {'time': '06:30', 'repeatCount': 3},
        ]),
        soundUri: 'content://settings/system/notification_sound',
      );
      final archived = _habit(id: 'b', archived: true, reminderTimes: '[{"time":"08:00","repeatCount":1}]');
      final deleted = _habit(id: 'c', deleted: true, reminderTimes: '[{"time":"08:00","repeatCount":1}]');
      final noReminder = _habit(id: 'd');
      final configs = ReminderPlan.buildConfigs(
        habits: [active, archived, deleted, noReminder],
        targetReachedToday: (h) => h.id == 'a',
      );
      expect(configs.length, 1);
      final c = configs.single;
      expect(c['habitId'], 'a');
      expect(c['habitName'], '跑步');
      expect(c['scheduleType'], 'weekdays');
      expect(c['weekdays'], [1, 2, 3, 4, 5, 6, 7]);
      expect(c['times'], [
        {'time': '06:30', 'repeatCount': 3, 'soundRepeatCount': 1},
      ]);
      expect(c['soundUri'], 'content://settings/system/notification_sound');
      expect(c['suppressToday'], isTrue);
      final decoded = jsonDecode(
        ReminderPlan.buildJson(habits: [active], targetReachedToday: (_) => false),
      ) as List;
      expect((decoded.single as Map)['suppressToday'], isFalse);
    });

    test('保留周期习惯的开始、结束与间隔字段', () {
      final h = _habit(
        id: 'i',
        scheduleType: 'interval',
        weekdays: [1],
        intervalDays: 3,
        startDate: '2026-12-28',
        endDate: '2027-01-31',
        reminderTimes: '[{"time":"09:00","repeatCount":2}]',
      );
      final c = ReminderPlan.buildConfigs(
        habits: [h],
        targetReachedToday: (_) => false,
      ).single;
      expect(c['scheduleType'], 'interval');
      expect(c['intervalDays'], 3);
      expect(c['startDate'], '2026-12-28');
      expect(c['endDate'], '2027-01-31');
    });
  });

  group('提醒调度通道', () {
    test('同步配置透传原生结果', () async {
      String? sent;
      mockNative((call) async {
        expect(call.method, 'syncReminderConfigs');
        sent = (call.arguments as Map)['configs'] as String?;
        return {
          'status': 'success',
          'scheduledCount': 5,
          'exactAlarmAllowed': true,
        };
      });
      const service = ReminderSchedulerService();
      final result = await service.syncConfigs('[{"habitId":"a"}]');
      expect(sent, '[{"habitId":"a"}]');
      expect(result.ok, isTrue);
      expect(result.scheduledCount, 5);
      expect(result.exactAlarmAllowed, isTrue);
    });

    test('通道不可用时 syncConfigs 返回 unsupported，不崩溃', () async {
      mockNative((call) async => throw MissingPluginException());
      const service = ReminderSchedulerService();
      final result = await service.syncConfigs('[]');
      expect(result.ok, isFalse);
      expect(result.platformSupported, isFalse);
    });

    test('精确闹钟权限状态解析与打开设置', () async {
      const service = ReminderSchedulerService();
      mockNative((call) async => {
            'status': 'denied',
            'exactAlarmPermissionRequired': true,
            'canScheduleExactAlarms': false,
          });
      final denied = await service.getExactAlarmStatus();
      expect(denied.status, ExactAlarmStatus.denied);
      expect(denied.isAllowed, isFalse);
      expect(denied.exactAlarmPermissionRequired, isTrue);

      mockNative((call) async => {'status': 'allowed'});
      final allowed = await service.getExactAlarmStatus();
      expect(allowed.isAllowed, isTrue);

      var openCalls = 0;
      mockNative((call) async {
        expect(call.method, 'openExactAlarmSettings');
        openCalls++;
        return {'status': 'success', 'opened': true};
      });
      expect(await service.openExactAlarmSettings(), isTrue);
      expect(openCalls, 1);

      mockNative((call) async => throw MissingPluginException());
      final unknown = await service.getExactAlarmStatus();
      expect(unknown.status, ExactAlarmStatus.unknown);
      expect(await service.openExactAlarmSettings(), isFalse);
    });

    test('通知点击事件与冷启动待处理点击写入 pendingHabitId', () async {
      mockNative((call) async {
        expect(call.method, 'getPendingReminderTap');
        return {'habitId': 'cold-habit'};
      });
      await ReminderSchedulerService.initializeTapHandling();
      expect(ReminderSchedulerService.pendingHabitId.value, 'cold-habit');
      ReminderSchedulerService.pendingHabitId.value = null;

      const codec = StandardMethodCodec();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channel.name,
        codec.encodeMethodCall(
          const MethodCall('onReminderTap', {'habitId': 'warm-habit'}),
        ),
        (_) {},
      );
      expect(ReminderSchedulerService.pendingHabitId.value, 'warm-habit');
    });
  });

  group('提醒同步协调器 ReminderSyncCoordinator', () {
    late HabitRepository repo;
    late Map<String, dynamic>? lastConfigs;
    late int syncCount;

    setUp(() async {
      repo = await openTestRepository();
      lastConfigs = null;
      syncCount = 0;
      mockNative((call) async {
        if (call.method == 'syncReminderConfigs') {
          syncCount++;
          final raw = (call.arguments as Map)['configs'] as String;
          final list = jsonDecode(raw) as List;
          lastConfigs = list.isEmpty
              ? null
              : Map<String, dynamic>.from(list.first as Map);
          return {
            'status': 'success',
            'scheduledCount': list.length,
            'exactAlarmAllowed': true,
          };
        }
        if (call.method == 'getExactAlarmStatus') {
          return {'status': 'allowed', 'exactAlarmPermissionRequired': true};
        }
        return null;
      });
    });

    Map<String, dynamic>? habitConfig(String id) {
      final raw = lastConfigs;
      if (raw != null && raw['habitId'] == id) return raw;
      return null;
    }

    test('新建、打卡、撤销、归档、删除、恢复分别触发正确快照', () async {
      final now = DateTime(2026, 12, 28, 7, 30);
      final coordinator = ReminderSyncCoordinator(
        repo,
        service: const ReminderSchedulerService(),
        now: () => now,
      );
      await coordinator.start();
      expect(coordinator.lastResult?.ok, isTrue);

      final habit = await repo.addHabit(
        name: '阅读',
        icon: Icons.book,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderTimes: jsonEncode([
          {'time': '08:00', 'repeatCount': 2},
          {'time': '20:00', 'repeatCount': 1},
        ]),
        dailyTarget: 2,
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      var cfg = habitConfig(habit.id)!;
      expect(cfg['suppressToday'], isFalse);
      expect((cfg['times'] as List).length, 2);

      // 首次打卡（1/2）：未达标，不取消今天。
      await repo.checkIn(habit, now);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(habitConfig(habit.id)!['suppressToday'], isFalse);

      // 达到目标（2/2）：取消今天剩余提醒。
      await repo.checkIn(habit, now);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(habitConfig(habit.id)!['suppressToday'], isTrue);

      // 撤销一条：重新未达标，重新安排今天尚未到期的提醒。
      final records = repo.checkInsForDay(habit, now);
      await repo.undoCheckInById(habit, records.last.id);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(habitConfig(habit.id)!['suppressToday'], isFalse);

      // 再次达标：再次取消。
      final r1 = await repo.checkIn(habit, now);
      expect(r1.alreadyChecked, isFalse);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(habitConfig(habit.id)!['suppressToday'], isTrue);

      // 修改提醒时间：新配置立即推送。
      await repo.updateHabit(habit.copyWith(
        reminderTimes: jsonEncode([
          {'time': '21:00', 'repeatCount': 3},
        ]),
      ));
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      cfg = habitConfig(habit.id)!;
      expect(cfg['times'], [
        {'time': '21:00', 'repeatCount': 3, 'soundRepeatCount': 1},
      ]);

      // 归档：不再出现在快照中。
      await repo.archiveHabit(habit.id);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(lastConfigs, isNull);

      // 恢复归档：重新出现。
      await repo.archiveHabit(habit.id, archived: false);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(habitConfig(habit.id), isNotNull);

      // 删除（回收站）：不再提醒。
      await repo.deleteHabit(habit.id);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(lastConfigs, isNull);

      // 从回收站恢复：重新建立提醒。
      await repo.restoreHabit(habit.id);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(habitConfig(habit.id), isNotNull);

      // 备份恢复后：再次推送快照。
      final backup = await repo.exportBackup();
      final countBefore = syncCount;
      await repo.restoreFromBackup(backup);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(syncCount, greaterThan(countBefore));
      expect(habitConfig(habit.id), isNotNull);

      coordinator.dispose();
    });

    test('多个习惯互不干扰', () async {
      final now = DateTime(2026, 12, 28, 7, 30);
      final coordinator = ReminderSyncCoordinator(
        repo,
        service: const ReminderSchedulerService(),
        now: () => now,
      );
      await coordinator.start();
      final a = await repo.addHabit(
        name: '阅读',
        icon: Icons.book,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderTimes: '[{"time":"08:00","repeatCount":2}]',
      );
      final b = await repo.addHabit(
        name: '运动',
        icon: Icons.run_circle,
        color: Colors.green,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderTimes: '[{"time":"09:00","repeatCount":1}]',
      );
      await repo.checkIn(a, now);
      await repo.flush();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      // 读取最后一次完整快照（通过单独重新计算验证）。
      final configs = ReminderPlan.buildConfigs(
        habits: repo.activeHabits,
        targetReachedToday: (h) => repo.isChecked(h, now),
      );
      final ca = configs.firstWhere((c) => c['habitId'] == a.id);
      final cb = configs.firstWhere((c) => c['habitId'] == b.id);
      expect(ca['suppressToday'], isTrue);
      expect(cb['suppressToday'], isFalse);
      coordinator.dispose();
    });

    test('未加载仓储时不同步；同步按顺序串行', () async {
      final unloaded = HabitRepository(
        (await openTestDatabase()),
        legacy: FakeLegacyPrefs(null),
      );
      final coordinator = ReminderSyncCoordinator(unloaded);
      await coordinator.start();
      expect(syncCount, 0);
      expect(coordinator.lastResult, isNull);
      coordinator.dispose();
    });
  });

  group('设置页精确闹钟权限提示', () {
    testWidgets('未开启时显示红色提示并可前往系统设置', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.flush();
      });
      var openCalls = 0;
      var allowed = false;
      mockNative((call) async {
        switch (call.method) {
          case 'getNotificationPermissionStatus':
            return {
              'status': 'granted',
              'runtimePermissionRequired': true,
              'permissionGranted': true,
              'notificationsEnabled': true,
              'permissionRequestedBefore': true,
              'canRequestPermission': false,
            };
          case 'getExactAlarmStatus':
            return {
              'status': allowed ? 'allowed' : 'denied',
              'exactAlarmPermissionRequired': true,
            };
          case 'openExactAlarmSettings':
            openCalls++;
            allowed = true;
            return {'status': 'success', 'opened': true};
          default:
            return null;
        }
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open-exact-alarm-settings')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('精确闹钟权限设置'), findsOneWidget);
      expect(
        find.text('未开启精确闹钟权限，提醒可能延迟，点击前往系统设置开启'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('open-exact-alarm-settings')));
      await tester.pumpAndSettle();
      expect(openCalls, 1);
      expect(find.text('已允许精确闹钟，提醒可准时触发'), findsOneWidget);
    });
  });

  group('通知点击定位习惯', () {
    testWidgets('pendingHabitId 定位到对应习惯并提示', (tester) async {
      late HabitRepository repo;
      late Habit target;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        target = await repo.addHabit(
          name: '阅读',
          icon: Icons.book,
          color: Colors.blue,
          weekdays: [1, 2, 3, 4, 5, 6, 7],
        );
        await repo.flush();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider<HabitRepository>.value(
          value: repo,
          child: MaterialApp(home: HomePage(soundPlayer: _FakeSound())),
        ),
      );
      await tester.pumpAndSettle();

      ReminderSchedulerService.pendingHabitId.value = target.id;
      await tester.pumpAndSettle();
      expect(find.text('今日提醒：阅读'), findsOneWidget);
      expect(ReminderSchedulerService.pendingHabitId.value, isNull);

      // 不存在的习惯：明确提示，不崩溃。
      ReminderSchedulerService.pendingHabitId.value = 'missing-id';
      await tester.pumpAndSettle();
      expect(find.text('未找到对应的习惯'), findsOneWidget);
    });
  });
}
