import 'package:flutter/services.dart';

/// 系统声音选择器返回结果。
class ReminderSoundSelection {
  const ReminderSoundSelection({this.uri, this.name});

  /// null 表示系统默认，空字符串表示静音。
  final String? uri;
  final String? name;
}

/// Android 系统通知铃声选择、试听与 URI 校验的桥接。
class ReminderSoundService {
  static const MethodChannel _channel =
      MethodChannel('daily_habit/reminder_sound');

  /// 打开系统通知铃声选择器。
  ///
  /// 用户取消时返回 null；选择成功时返回 URI 与可读名称。
  Future<ReminderSoundSelection?> pickNotificationSound({
    String? currentUri,
  }) async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'pickNotificationSound',
        <String, Object?>{'currentUri': currentUri},
      );
      if (result == null) return null;
      return ReminderSoundSelection(
        uri: result['uri'] as String?,
        name: result['name'] as String?,
      );
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 试听指定声音。静音返回 true 且不播放。
  /// 失败返回 false，调用方应给出明确反馈。
  Future<bool> playPreview(String? uri) async {
    try {
      final ok = await _channel.invokeMethod<bool>('playPreview', <String, Object?>{
        'uri': uri,
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// 停止试听并释放播放资源。
  Future<void> stopPreview() async {
    try {
      await _channel.invokeMethod<void>('stopPreview');
    } catch (_) {
      // 忽略平台通道异常，避免编辑页崩溃。
    }
  }

  /// 安全检测 URI 是否有效。静音与系统默认视为有效。
  Future<bool> validateSoundUri(String? uri) async {
    try {
      final ok = await _channel.invokeMethod<bool>('validateSoundUri', <String, Object?>{
        'uri': uri,
      });
      return ok ?? true;
    } on PlatformException {
      return true;
    } catch (_) {
      return true;
    }
  }
}