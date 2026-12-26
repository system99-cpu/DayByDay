/// 提醒提示音状态辅助。
///
/// 现有字段仅 `reminderSoundUri` / `reminderSoundName`：
/// - `null` URI 表示系统默认声音；
/// - 空字符串（或常见静音哨兵值）表示静音；
/// - 其他非空字符串表示指定系统声音。
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 提醒提示音的三种明确状态。
enum ReminderSoundState {
  systemDefault,
  mute,
  custom,
}

/// 静音哨兵值。保存到 `reminderSoundUri` 时使用空字符串，
/// 以与系统默认（null）明确区分。
const String kReminderSoundMuteUri = '';

/// 将各种静音哨兵值统一为 [kReminderSoundMuteUri]。
String? normalizeReminderSoundUri(String? uri) {
  if (uri == null) return null;
  final trimmed = uri.trim();
  if (trimmed.isEmpty) return kReminderSoundMuteUri;
  final lower = trimmed.toLowerCase();
  if (lower == 'mute' || lower == 'silent' || lower == 'none' ||
      lower == 'off') {
    return kReminderSoundMuteUri;
  }
  return trimmed;
}

/// 判断 URI 是否表示静音。
bool isMuteReminderSoundUri(String? uri) {
  final normalized = normalizeReminderSoundUri(uri);
  return normalized != null && normalized == kReminderSoundMuteUri;
}

/// 判断 URI 是否表示系统默认声音。
bool isSystemDefaultReminderSoundUri(String? uri) => uri == null;

/// 返回提醒提示音状态。
ReminderSoundState reminderSoundStateOf(String? uri) {
  if (uri == null) return ReminderSoundState.systemDefault;
  if (isMuteReminderSoundUri(uri)) return ReminderSoundState.mute;
  return ReminderSoundState.custom;
}

/// 返回给 Android 通知渠道使用的稳定、可重复计算的渠道 ID。
///
/// 规则：
/// - 系统默认：`habit_reminder_default`
/// - 静音：`habit_reminder_mute`
/// - 指定声音：`habit_reminder_` + URI 的稳定哈希
String reminderNotificationChannelId({
  String? soundUri,
  String? soundName,
}) {
  final normalized = normalizeReminderSoundUri(soundUri);
  if (normalized == null) return 'habit_reminder_default';
  if (normalized == kReminderSoundMuteUri) return 'habit_reminder_mute';
  // 使用 SHA-256 生成稳定、低碰撞的渠道 ID，避免不同 URI 复用同一渠道。
  final digest = sha256.convert(utf8.encode(normalized));
  return 'habit_reminder_${digest.toString()}';
}

/// 判断两个声音配置是否应复用同一通知渠道。
bool sameReminderNotificationChannel({
  String? soundUriA,
  String? soundNameA,
  String? soundUriB,
  String? soundNameB,
}) {
  return reminderNotificationChannelId(soundUri: soundUriA, soundName: soundNameA) ==
      reminderNotificationChannelId(soundUri: soundUriB, soundName: soundNameB);
}