import 'package:daily_habit/pages/settings_page.dart';
import 'package:daily_habit/services/reminder_notification_service.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:daily_habit/utils/reminder_sound.dart';
import 'package:daily_habit/widgets/notification_permission_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_utils.dart';

const MethodChannel _schedulerChannel = MethodChannel(
  'daily_habit/reminder_scheduler',
);

/// 模拟原生端渠道解析规则（与 Kotlin 端 ReminderNotificationLogic 一致）。
Map<String, Object?> _nativeChannelResult(
  Map<Object?, Object?> args, {
  bool customUsable = true,
}) {
  final soundUri = args['soundUri'] as String?;
  final state = reminderSoundStateOf(soundUri);
  final requested = reminderNotificationChannelId(soundUri: soundUri);
  final fallback = state == ReminderSoundState.custom && !customUsable;
  return {
    'status': fallback ? 'fallback' : 'success',
    'channelId': fallback ? 'habit_reminder_default' : requested,
    'requestedChannelId': requested,
    'soundState': switch (state) {
      ReminderSoundState.systemDefault => 'default',
      ReminderSoundState.mute => 'mute',
      ReminderSoundState.custom => 'custom',
    },
    'fallback': fallback,
    'created': true,
    'diagnostic': fallback ? 'custom_sound_unusable:$requested' : null,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const service = ReminderNotificationService();

  void mockNative(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_schedulerChannel, handler);
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_schedulerChannel, null);
  });

  group('UX6-1A 通知权限状态', () {
    test('查询已授权与未授权状态', () async {
      mockNative((call) async {
        expect(call.method, 'getNotificationPermissionStatus');
        return {
          'status': 'granted',
          'runtimePermissionRequired': true,
          'permissionGranted': true,
          'notificationsEnabled': true,
          'permissionRequestedBefore': true,
          'canRequestPermission': false,
        };
      });
      final granted = await service.getNotificationPermissionStatus();
      expect(granted.status, ReminderNotificationPermissionStatus.granted);
      expect(granted.isGranted, isTrue);
      expect(granted.runtimePermissionRequired, isTrue);

      mockNative(
        (call) async => {
          'status': 'denied',
          'runtimePermissionRequired': true,
          'permissionGranted': false,
          'notificationsEnabled': true,
          'permissionRequestedBefore': false,
          'canRequestPermission': true,
        },
      );
      final denied = await service.getNotificationPermissionStatus();
      expect(denied.status, ReminderNotificationPermissionStatus.denied);
      expect(denied.canRequestPermission, isTrue);
    });

    test('平台通道不可用时状态为 unknown，不假装已授权', () async {
      mockNative((call) async => throw MissingPluginException());
      final result = await service.getNotificationPermissionStatus();
      expect(result.status, ReminderNotificationPermissionStatus.unknown);
      expect(result.isGranted, isFalse);
    });

    test('申请权限透传原生结果', () async {
      var called = false;
      mockNative((call) async {
        expect(call.method, 'requestNotificationPermission');
        called = true;
        return {
          'status': 'denied',
          'runtimePermissionRequired': true,
          'permissionGranted': false,
          'notificationsEnabled': true,
          'permissionRequestedBefore': true,
          'canRequestPermission': false,
        };
      });
      final result = await service.requestNotificationPermission();
      expect(called, isTrue);
      expect(result.status, ReminderNotificationPermissionStatus.denied);
      expect(result.canRequestPermission, isFalse);
    });
  });

  group('UX6-1A 通知渠道创建', () {
    test('默认声音渠道 ID 为 habit_reminder_default', () async {
      Map<Object?, Object?>? received;
      mockNative((call) async {
        expect(call.method, 'createNotificationChannel');
        received = call.arguments as Map<Object?, Object?>;
        return _nativeChannelResult(received!);
      });
      final result = await service.createNotificationChannel(soundUri: null);
      expect(received!['soundUri'], isNull);
      expect(result.status, 'success');
      expect(result.isReady, isTrue);
      expect(result.channelId, 'habit_reminder_default');
      expect(result.requestedChannelId, 'habit_reminder_default');
      expect(result.fallback, isFalse);
      expect(result.soundState, 'default');
    });

    test('静音渠道 ID 为 habit_reminder_mute，静音哨兵归一化为空字符串', () async {
      final sent = <Object?>[];
      mockNative((call) async {
        final args = call.arguments as Map<Object?, Object?>;
        sent.add(args['soundUri']);
        return _nativeChannelResult(args);
      });
      for (final raw in ['', 'mute', 'SILENT', '  ']) {
        final result = await service.createNotificationChannel(
          soundUri: raw,
          soundName: '静音',
        );
        expect(result.status, 'success');
        expect(result.channelId, 'habit_reminder_mute');
        expect(result.soundState, 'mute');
      }
      expect(sent, everyElement(''));
    });

    test('自定义声音渠道 ID 使用 SHA-256 规则', () async {
      const uri = 'content://sound/1';
      mockNative(
        (call) async =>
            _nativeChannelResult(call.arguments as Map<Object?, Object?>),
      );
      final result = await service.createNotificationChannel(
        soundUri: uri,
        soundName: '铃声',
      );
      expect(result.status, 'success');
      expect(result.soundState, 'custom');
      expect(result.channelId, reminderNotificationChannelId(soundUri: uri));
      expect(result.channelId, startsWith('habit_reminder_'));
      expect(result.channelId!.length, 'habit_reminder_'.length + 64);
      expect(
        result.channelId,
        'habit_reminder_64891e366a1d19888f647c3a1183fc665fab990157f8dcc8e389193f93d6a5d5',
      );
    });

    test('不同 URI 生成不同渠道 ID，相同 URI 复用渠道', () async {
      mockNative(
        (call) async =>
            _nativeChannelResult(call.arguments as Map<Object?, Object?>),
      );
      final a1 = await service.createNotificationChannel(
        soundUri: 'content://sound/1',
      );
      final a2 = await service.createNotificationChannel(
        soundUri: 'content://sound/1',
      );
      final b = await service.createNotificationChannel(
        soundUri: 'content://sound/2',
      );
      expect(a1.channelId, a2.channelId);
      expect(a1.channelId, isNot(b.channelId));
      expect(a1.channelId, isNot('habit_reminder_default'));
      expect(a1.channelId, isNot('habit_reminder_mute'));
    });

    test('无效自定义 URI 回退默认声音并带诊断信息', () async {
      mockNative(
        (call) async => _nativeChannelResult(
          call.arguments as Map<Object?, Object?>,
          customUsable: false,
        ),
      );
      final result = await service.createNotificationChannel(
        soundUri: 'content://broken/1',
      );
      expect(result.status, 'fallback');
      expect(result.isReady, isTrue);
      expect(result.fallback, isTrue);
      expect(result.channelId, 'habit_reminder_default');
      expect(
        result.requestedChannelId,
        reminderNotificationChannelId(soundUri: 'content://broken/1'),
      );
      expect(result.diagnostic, isNotNull);
    });

    test('不支持平台时返回明确失败状态', () async {
      mockNative((call) async => throw MissingPluginException());
      final result = await service.createNotificationChannel(soundUri: null);
      expect(result.status, 'unsupported');
      expect(result.isReady, isFalse);
      expect(result.channelId, isNull);
    });
  });

  group('UX6-1A 测试通知', () {
    test('权限未授予时发送通知明确失败，不假装成功', () async {
      mockNative((call) async {
        expect(call.method, 'showTestNotification');
        return {'status': 'permission_denied', 'message': '通知权限未开启，无法显示通知'};
      });
      final result = await service.showTestNotification(
        title: '测试习惯',
        soundUri: null,
      );
      expect(result.sent, isFalse);
      expect(result.permissionDenied, isTrue);
      expect(result.channelId, isNull);
    });

    test('发送参数包含标题、固定正文与归一化声音 URI', () async {
      final calls = <Map<Object?, Object?>>[];
      mockNative((call) async {
        final args = call.arguments as Map<Object?, Object?>;
        calls.add(args);
        return {
          'status': 'success',
          'channelId': 'habit_reminder_mute',
          'fallback': false,
          'notificationId': 42001,
        };
      });
      final result = await service.showTestNotification(
        title: '测试习惯',
        body: '到时间打卡了',
        soundUri: 'MUTE',
        soundName: '静音',
      );
      expect(result.sent, isTrue);
      expect(result.channelId, 'habit_reminder_mute');
      expect(calls.single['title'], '测试习惯');
      expect(calls.single['body'], '到时间打卡了');
      expect(calls.single['soundUri'], '');
    });

    test('重复发送测试通知使用相同标识，不产生重复通知', () async {
      final results = <Map<String, Object?>>[];
      mockNative((call) async {
        final r = {
          'status': 'success',
          'channelId': 'habit_reminder_default',
          'fallback': false,
          'notificationId': 42001,
          'notificationTag': 'daily_habit_test_reminder',
        };
        results.add(r);
        return r;
      });
      final first = await service.showTestNotification(title: '测试习惯');
      final second = await service.showTestNotification(title: '测试习惯');
      expect(first.sent, isTrue);
      expect(second.sent, isTrue);
      expect(results.length, 2);
      expect(results[0]['notificationId'], results[1]['notificationId']);
      expect(results[0]['notificationTag'], results[1]['notificationTag']);
      // 原生端 notify(tag, id, ...) 使用固定 tag + id，新通知替换旧通知。
      expect(results[0]['notificationId'], 42001);
      expect(results[0]['notificationTag'], 'daily_habit_test_reminder');
    });

    test('自定义声音回退时发送成功并标记 fallback', () async {
      mockNative(
        (call) async => {
          'status': 'success',
          'channelId': 'habit_reminder_default',
          'requestedChannelId': reminderNotificationChannelId(
            soundUri: 'content://broken/1',
          ),
          'fallback': true,
          'diagnostic': 'custom_sound_unusable',
        },
      );
      final result = await service.showTestNotification(
        title: '测试习惯',
        soundUri: 'content://broken/1',
      );
      expect(result.sent, isTrue);
      expect(result.fallback, isTrue);
      expect(result.channelId, 'habit_reminder_default');
    });

    test('取消测试通知返回成功状态', () async {
      mockNative((call) async {
        expect(call.method, 'cancelTestNotification');
        return {
          'status': 'success',
          'cancelled': true,
          'notificationId': 42001,
        };
      });
      expect(await service.cancelTestNotification(), isTrue);
    });

    test('平台异常时发送返回明确错误状态', () async {
      mockNative(
        (call) async => throw PlatformException(code: 'boom', message: '失败'),
      );
      final result = await service.showTestNotification(title: '测试习惯');
      expect(result.sent, isFalse);
      expect(result.status, 'error');
      expect(result.message, '失败');
    });
  });

  group('UX6-1A 设置页提醒通知区域', () {
    testWidgets('显示权限状态、允许通知、系统设置入口与测试通知反馈', (tester) async {
      late HabitRepository repo;
      await tester.runAsync(() async {
        repo = await openTestRepository();
        await repo.flush();
      });
      PackageInfo.setMockInitialValues(
        appName: '至千里',
        packageName: 'com.funny.habit.daily_habit',
        version: '9.9.9',
        buildNumber: '99',
        buildSignature: '',
      );
      var granted = false;
      var showCalls = 0;
      var openSettingsCalls = 0;
      mockNative((call) async {
        switch (call.method) {
          case 'getNotificationPermissionStatus':
            return {
              'status': granted ? 'granted' : 'denied',
              'runtimePermissionRequired': true,
              'permissionGranted': granted,
              'notificationsEnabled': true,
              'permissionRequestedBefore': granted,
              'canRequestPermission': !granted,
            };
          case 'requestNotificationPermission':
            granted = true;
            return {
              'status': 'granted',
              'runtimePermissionRequired': true,
              'permissionGranted': true,
              'notificationsEnabled': true,
              'permissionRequestedBefore': true,
              'canRequestPermission': false,
            };
          case 'openNotificationSettings':
            openSettingsCalls++;
            return {'status': 'success', 'opened': true};
          case 'showTestNotification':
            showCalls++;
            return {'status': 'permission_denied', 'message': '通知权限未开启，无法显示通知'};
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
        find.byKey(const ValueKey('notification-permission')),
        200,
      );
      await tester.pumpAndSettle();

      expect(find.text('提醒通知'), findsOneWidget);
      expect(find.text('通知权限'), findsOneWidget);
      expect(find.textContaining('尚未允许，请点击右侧按钮授权'), findsOneWidget);
      expect(find.textContaining('是否允许显示提醒通知：否'), findsOneWidget);
      expect(find.text('允许通知'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('request-notification-permission')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('已允许显示提醒通知'), findsOneWidget);
      expect(find.textContaining('是否允许显示提醒通知：是'), findsOneWidget);
      expect(find.text('允许通知'), findsNothing);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open-notification-settings')),
        200,
      );
      await tester.tap(
        find.byKey(const ValueKey('open-notification-settings')),
      );
      await tester.pumpAndSettle();
      expect(openSettingsCalls, 1);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('send-test-notification')),
        200,
      );
      await tester.tap(find.byKey(const ValueKey('send-test-notification')));
      await tester.pumpAndSettle();
      expect(find.text('系统默认声音'), findsOneWidget);
      expect(find.text('静音'), findsOneWidget);
      expect(find.text('自定义声音'), findsOneWidget);
      await tester.tap(find.text('系统默认声音'));
      await tester.pumpAndSettle();
      expect(showCalls, 1);
      expect(find.text('通知权限未开启，无法显示通知'), findsOneWidget);
      await tester.runAsync(() => repo.flush());
    });
  });

  group('UX6-1A 启动通知权限提示', () {
    Map<String, Object?> permissionMap({
      required bool granted,
      bool canRequest = false,
      bool shouldShowRationale = false,
    }) => {
      'status': granted ? 'granted' : 'denied',
      'runtimePermissionRequired': true,
      'permissionGranted': granted,
      'notificationsEnabled': true,
      'permissionRequestedBefore': !canRequest,
      'shouldShowRequestPermissionRationale': shouldShowRationale,
      'canRequestPermission': canRequest,
    };

    Future<void> pumpPrompt(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: NotificationPermissionPrompt(child: Scaffold(body: Text('首页'))),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder dialog() =>
        find.byKey(const ValueKey('notification-permission-dialog'));

    testWidgets('未授权时启动弹窗，点稍后下次启动仍弹窗', (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockNative(
        (call) async => permissionMap(granted: false, canRequest: true),
      );

      await pumpPrompt(tester);
      expect(dialog(), findsOneWidget);
      expect(find.text('开启通知权限'), findsOneWidget);
      expect(find.text('不再提示'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('notification-prompt-later')));
      await tester.pumpAndSettle();
      expect(dialog(), findsNothing);

      // 模拟下次启动：未勾选“不再提示”，应再次弹窗。
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await pumpPrompt(tester);
      expect(dialog(), findsOneWidget);
    });

    testWidgets('勾选不再提示后不再弹窗', (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockNative(
        (call) async => permissionMap(granted: false, canRequest: true),
      );

      await pumpPrompt(tester);
      expect(dialog(), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('notification-prompt-suppress')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('notification-prompt-later')));
      await tester.pumpAndSettle();
      expect(dialog(), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kNotificationPromptSuppressedKey), isTrue);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await pumpPrompt(tester);
      expect(dialog(), findsNothing);
    });

    testWidgets('勾选不再提示后点弹窗外不关闭，按返回键关闭并记录选择', (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockNative(
        (call) async => permissionMap(granted: false, canRequest: true),
      );

      await pumpPrompt(tester);
      expect(dialog(), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('notification-prompt-suppress')),
      );
      await tester.pump();

      // 点弹窗外的遮罩不再关闭弹窗。
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(dialog(), findsOneWidget);

      // 系统返回键关闭弹窗，等同“稍后”，并保存“不再提示”。
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(dialog(), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kNotificationPromptSuppressedKey), isTrue);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await pumpPrompt(tester);
      expect(dialog(), findsNothing);
    });

    testWidgets('去开启调用系统权限申请，授权后不再弹窗', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var granted = false;
      var requestCalls = 0;
      mockNative((call) async {
        if (call.method == 'requestNotificationPermission') {
          requestCalls++;
          granted = true;
        }
        return permissionMap(granted: granted, canRequest: !granted);
      });

      await pumpPrompt(tester);
      expect(dialog(), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('notification-prompt-open')));
      await tester.pumpAndSettle();
      expect(requestCalls, 1);
      expect(dialog(), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await pumpPrompt(tester);
      expect(dialog(), findsNothing);
    });

    testWidgets('拒绝后仍提示，系统不再弹窗时去开启跳转系统通知设置', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var requestCalls = 0;
      var openSettingsCalls = 0;
      mockNative(
        (call) async => permissionMap(granted: false, canRequest: true),
      );

      await pumpPrompt(tester);
      expect(dialog(), findsOneWidget);
      // 首次点击去开启调用系统申请；模拟拒绝后仍弹窗。
      mockNative((call) async {
        if (call.method == 'requestNotificationPermission') {
          requestCalls++;
          return permissionMap(granted: false, canRequest: false);
        }
        return permissionMap(granted: false, canRequest: false);
      });
      await tester.tap(find.byKey(const ValueKey('notification-prompt-open')));
      await tester.pumpAndSettle();
      expect(requestCalls, 1);
      expect(dialog(), findsOneWidget);

      // 系统不再弹窗：改为打开系统通知设置。
      mockNative((call) async {
        if (call.method == 'openNotificationSettings') {
          openSettingsCalls++;
          return {'status': 'success', 'opened': true};
        }
        return permissionMap(granted: false, canRequest: false);
      });
      await tester.tap(find.byKey(const ValueKey('notification-prompt-open')));
      await tester.pumpAndSettle();
      expect(openSettingsCalls, 1);
      expect(dialog(), findsNothing);
    });

    testWidgets('已授权或平台通道不可用时不弹窗', (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockNative((call) async => permissionMap(granted: true));
      await pumpPrompt(tester);
      expect(dialog(), findsNothing);

      mockNative((call) async => throw MissingPluginException());
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await pumpPrompt(tester);
      expect(dialog(), findsNothing);
    });

    testWidgets('权限状态异常时也弹窗提示', (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockNative(
        (call) async => throw PlatformException(code: 'boom', message: '查询失败'),
      );
      await pumpPrompt(tester);
      expect(dialog(), findsOneWidget);
      expect(find.textContaining('无法确认通知权限状态：查询失败'), findsOneWidget);
    });
  });
}
