import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../utils/reminder_sound.dart';

/// 通知权限状态。
enum ReminderNotificationPermissionStatus { granted, denied, unknown }

/// 通知权限查询结果。
class ReminderNotificationPermission {
  const ReminderNotificationPermission({
    required this.status,
    this.runtimePermissionRequired = false,
    this.permissionGranted = false,
    this.notificationsEnabled = false,
    this.permissionRequestedBefore = false,
    this.shouldShowRationale = false,
    this.canRequestPermission = false,
    this.platformSupported = false,
    this.error,
  });

  const ReminderNotificationPermission.unknown({
    String? error,
    bool platformSupported = false,
  }) : this(
          status: ReminderNotificationPermissionStatus.unknown,
          error: error,
          platformSupported: platformSupported,
        );

  final ReminderNotificationPermissionStatus status;

  /// Android 13+ 需要 POST_NOTIFICATIONS 运行时权限。
  final bool runtimePermissionRequired;
  final bool permissionGranted;
  final bool notificationsEnabled;
  final bool permissionRequestedBefore;
  final bool shouldShowRationale;
  final bool canRequestPermission;

  /// 原生通道可用并返回了结果（非 Android 平台为 false）。
  final bool platformSupported;
  final String? error;

  bool get isGranted => status == ReminderNotificationPermissionStatus.granted;

  factory ReminderNotificationPermission.fromMap(Map<Object?, Object?> map) {
    final status = switch (map['status'] as String?) {
      'granted' => ReminderNotificationPermissionStatus.granted,
      'denied' => ReminderNotificationPermissionStatus.denied,
      _ => ReminderNotificationPermissionStatus.unknown,
    };
    return ReminderNotificationPermission(
      status: status,
      runtimePermissionRequired: map['runtimePermissionRequired'] == true,
      permissionGranted: map['permissionGranted'] == true,
      notificationsEnabled: map['notificationsEnabled'] == true,
      permissionRequestedBefore: map['permissionRequestedBefore'] == true,
      shouldShowRationale: map['shouldShowRequestPermissionRationale'] == true,
      canRequestPermission: map['canRequestPermission'] == true,
      platformSupported: true,
    );
  }
}

/// 通知渠道创建结果。
class ReminderChannelResult {
  const ReminderChannelResult({
    required this.status,
    this.channelId,
    this.requestedChannelId,
    this.soundState,
    this.fallback = false,
    this.created = false,
    this.diagnostic,
    this.message,
  });

  /// success / fallback / error / unsupported。
  final String status;
  final String? channelId;
  final String? requestedChannelId;

  /// default / mute / custom。
  final String? soundState;

  /// 自定义声音不可用，已回退系统默认声音。
  final bool fallback;
  final bool created;
  final String? diagnostic;
  final String? message;

  bool get isReady => status == 'success' || status == 'fallback';

  factory ReminderChannelResult.fromMap(Map<Object?, Object?> map) {
    return ReminderChannelResult(
      status: (map['status'] as String?) ?? 'error',
      channelId: map['channelId'] as String?,
      requestedChannelId: map['requestedChannelId'] as String?,
      soundState: map['soundState'] as String?,
      fallback: map['fallback'] == true,
      created: map['created'] == true,
      diagnostic: map['diagnostic'] as String?,
      message: map['message'] as String?,
    );
  }
}

/// 测试通知发送结果。
class ReminderTestNotificationResult {
  const ReminderTestNotificationResult({
    required this.status,
    this.channelId,
    this.requestedChannelId,
    this.fallback = false,
    this.diagnostic,
    this.message,
  });

  /// success / permission_denied / error / unsupported。
  final String status;
  final String? channelId;
  final String? requestedChannelId;
  final bool fallback;
  final String? diagnostic;
  final String? message;

  bool get sent => status == 'success';

  bool get permissionDenied => status == 'permission_denied';
}

/// Android 提醒通知基础设施桥接（权限、渠道、测试通知）。
///
/// 只调用原生 daily_habit/reminder_scheduler 通道，不包含 AlarmManager 调度。
class ReminderNotificationService {
  const ReminderNotificationService();

  static const MethodChannel _channel =
      MethodChannel('daily_habit/reminder_scheduler');

  Future<ReminderNotificationPermission> getNotificationPermissionStatus() async {
    try {
      final map = await _channel
          .invokeMethod<Map<Object?, Object?>>('getNotificationPermissionStatus');
      if (map == null) {
        return const ReminderNotificationPermission.unknown(error: '返回为空');
      }
      return ReminderNotificationPermission.fromMap(map);
    } on PlatformException catch (e) {
      return ReminderNotificationPermission.unknown(
        error: e.message ?? e.code,
        platformSupported: true,
      );
    } catch (_) {
      return const ReminderNotificationPermission.unknown(
        error: '当前平台不支持通知权限查询',
      );
    }
  }

  /// Android 13+ 首次申请 POST_NOTIFICATIONS；已拒绝后不再重复弹窗。
  Future<ReminderNotificationPermission> requestNotificationPermission() async {
    try {
      final map = await _channel
          .invokeMethod<Map<Object?, Object?>>('requestNotificationPermission');
      if (map == null) {
        return const ReminderNotificationPermission.unknown(error: '返回为空');
      }
      return ReminderNotificationPermission.fromMap(map);
    } on PlatformException catch (e) {
      return ReminderNotificationPermission.unknown(
        error: e.message ?? e.code,
        platformSupported: true,
      );
    } catch (_) {
      return const ReminderNotificationPermission.unknown(
        error: '当前平台不支持通知权限申请',
      );
    }
  }

  Future<bool> openNotificationSettings() async {
    try {
      final map = await _channel
          .invokeMethod<Map<Object?, Object?>>('openNotificationSettings');
      return map?['status'] == 'success';
    } catch (_) {
      return false;
    }
  }

  /// 创建或复用渠道。soundUri 规则与 UX-4 一致：
  /// null = 系统默认，空字符串 = 静音，其他 = 自定义声音 URI。
  Future<ReminderChannelResult> createNotificationChannel({
    String? soundUri,
    String? soundName,
  }) async {
    final normalized = normalizeReminderSoundUri(soundUri);
    try {
      final map = await _channel
          .invokeMethod<Map<Object?, Object?>>('createNotificationChannel', {
        'soundUri': normalized,
        'soundName': soundName,
      });
      if (map == null) {
        return const ReminderChannelResult(status: 'error', message: '返回为空');
      }
      return ReminderChannelResult.fromMap(map);
    } on PlatformException catch (e) {
      return ReminderChannelResult(status: 'error', message: e.message ?? e.code);
    } catch (_) {
      return const ReminderChannelResult(
        status: 'unsupported',
        message: '当前平台不支持通知渠道',
      );
    }
  }

  /// 发送一条测试通知。权限未授予时返回 permission_denied，不假装已发送。
  Future<ReminderTestNotificationResult> showTestNotification({
    required String title,
    String body = '到时间打卡了',
    String? soundUri,
    String? soundName,
  }) async {
    final normalized = normalizeReminderSoundUri(soundUri);
    try {
      final map = await _channel
          .invokeMethod<Map<Object?, Object?>>('showTestNotification', {
        'title': title,
        'body': tr(body),
        'soundUri': normalized,
        'soundName': soundName,
      });
      if (map == null) {
        return const ReminderTestNotificationResult(
          status: 'error',
          message: '返回为空',
        );
      }
      return ReminderTestNotificationResult(
        status: (map['status'] as String?) ?? 'error',
        channelId: map['channelId'] as String?,
        requestedChannelId: map['requestedChannelId'] as String?,
        fallback: map['fallback'] == true,
        diagnostic: map['diagnostic'] as String?,
        message: map['message'] as String?,
      );
    } on PlatformException catch (e) {
      return ReminderTestNotificationResult(
        status: 'error',
        message: e.message ?? e.code,
      );
    } catch (_) {
      return const ReminderTestNotificationResult(
        status: 'unsupported',
        message: '当前平台不支持通知',
      );
    }
  }

  Future<bool> cancelTestNotification() async {
    try {
      final map = await _channel
          .invokeMethod<Map<Object?, Object?>>('cancelTestNotification');
      return map?['status'] == 'success';
    } catch (_) {
      return false;
    }
  }
}
