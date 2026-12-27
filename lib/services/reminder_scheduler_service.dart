import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 精确闹钟权限状态（Android 12+ 需要；低版本始终允许）。
enum ExactAlarmStatus { allowed, denied, unsupported, unknown }

/// 精确闹钟权限查询结果。
class ExactAlarmPermission {
  const ExactAlarmPermission({
    required this.status,
    this.exactAlarmPermissionRequired = false,
    this.error,
  });

  const ExactAlarmPermission.unknown({String? error})
      : this(status: ExactAlarmStatus.unknown, error: error);

  final ExactAlarmStatus status;
  final bool exactAlarmPermissionRequired;
  final String? error;

  bool get isAllowed => status == ExactAlarmStatus.allowed;
}

/// 提醒配置同步结果。
class ReminderSyncResult {
  const ReminderSyncResult({
    required this.status,
    this.scheduledCount = 0,
    this.exactAlarmAllowed = false,
    this.platformSupported = true,
    this.message,
  });

  /// success / error / unsupported。
  final String status;
  final int scheduledCount;
  final bool exactAlarmAllowed;
  final bool platformSupported;
  final String? message;

  bool get ok => status == 'success';
}

/// Android 定时提醒调度桥接（配置同步、精确闹钟权限、通知点击定位）。
///
/// 与 [ReminderNotificationService] 共用 `daily_habit/reminder_scheduler` 通道。
/// 提醒的实际排期与触发在原生端完成，这里只负责推送配置快照和接收点击事件。
class ReminderSchedulerService {
  const ReminderSchedulerService();

  static const MethodChannel channel =
      MethodChannel('daily_habit/reminder_scheduler');

  /// 用户点击提醒通知后要定位的习惯 id；消费后置回 null。
  static final ValueNotifier<String?> pendingHabitId = ValueNotifier(null);

  static bool _tapHandlerInstalled = false;

  static void _installTapHandler() {
    if (_tapHandlerInstalled) return;
    _tapHandlerInstalled = true;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'onReminderTap') {
        final args = call.arguments;
        final id = args is Map ? args['habitId'] as String? : null;
        if (id != null && id.isNotEmpty) {
          pendingHabitId.value = id;
        }
      }
      return null;
    });
  }

  /// 安装通知点击回调，并取走冷启动时待处理的点击（应用启动时调用一次）。
  static Future<void> initializeTapHandling() async {
    _installTapHandler();
    try {
      final map = await channel.invokeMethod<Map<Object?, Object?>>(
        'getPendingReminderTap',
      );
      final id = map?['habitId'] as String?;
      if (id != null && id.isNotEmpty) {
        pendingHabitId.value = id;
      }
    } catch (_) {
      // 平台不支持或通道不可用：忽略。
    }
  }

  /// 仅用于测试重置点击回调安装标记。
  @visibleForTesting
  static void resetTapHandlerForTest() {
    _tapHandlerInstalled = false;
    pendingHabitId.value = null;
    channel.setMethodCallHandler(null);
  }

  Future<ReminderSyncResult> syncConfigs(String configsJson) async {
    try {
      final map = await channel.invokeMethod<Map<Object?, Object?>>(
        'syncReminderConfigs',
        <String, Object?>{'configs': configsJson},
      );
      if (map == null) {
        return const ReminderSyncResult(
          status: 'unsupported',
          platformSupported: false,
        );
      }
      return ReminderSyncResult(
        status: (map['status'] as String?) ?? 'error',
        scheduledCount: map['scheduledCount'] as int? ?? 0,
        exactAlarmAllowed: map['exactAlarmAllowed'] == true,
        message: map['message'] as String?,
      );
    } on MissingPluginException {
      return const ReminderSyncResult(
        status: 'unsupported',
        platformSupported: false,
      );
    } on PlatformException catch (e) {
      return ReminderSyncResult(
        status: 'error',
        platformSupported: true,
        message: e.message ?? e.code,
      );
    } catch (_) {
      return const ReminderSyncResult(
        status: 'unsupported',
        platformSupported: false,
      );
    }
  }

  Future<ExactAlarmPermission> getExactAlarmStatus() async {
    try {
      final map = await channel.invokeMethod<Map<Object?, Object?>>(
        'getExactAlarmStatus',
      );
      if (map == null) {
        return const ExactAlarmPermission.unknown(error: '返回为空');
      }
      final raw = map['status'] as String?;
      final status = switch (raw) {
        'allowed' => ExactAlarmStatus.allowed,
        'denied' => ExactAlarmStatus.denied,
        'unsupported' => ExactAlarmStatus.unsupported,
        _ => ExactAlarmStatus.unknown,
      };
      return ExactAlarmPermission(
        status: status,
        exactAlarmPermissionRequired: map['exactAlarmPermissionRequired'] == true,
      );
    } on PlatformException catch (e) {
      return ExactAlarmPermission.unknown(error: e.message ?? e.code);
    } catch (_) {
      return const ExactAlarmPermission.unknown(error: '当前平台不支持精确闹钟权限查询');
    }
  }

  Future<bool> openExactAlarmSettings() async {
    try {
      final map = await channel.invokeMethod<Map<Object?, Object?>>(
        'openExactAlarmSettings',
      );
      return map?['status'] == 'success';
    } catch (_) {
      return false;
    }
  }
}
