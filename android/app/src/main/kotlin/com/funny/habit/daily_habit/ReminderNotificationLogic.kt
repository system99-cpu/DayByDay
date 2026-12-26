package com.funny.habit.daily_habit

import java.security.MessageDigest

/**
 * 提醒通知的纯逻辑规则（不依赖 Android API，便于 JVM 单元测试）。
 *
 * 渠道 ID 与静音判定规则必须与 Dart 端 lib/utils/reminder_sound.dart 保持一致：
 * - 系统默认：habit_reminder_default
 * - 静音：habit_reminder_mute
 * - 指定声音：habit_reminder_ + URI 的 SHA-256 十六进制
 */
object ReminderNotificationLogic {
    const val CHANNEL_DEFAULT = "habit_reminder_default"
    const val CHANNEL_MUTE = "habit_reminder_mute"
    const val CHANNEL_CUSTOM_PREFIX = "habit_reminder_"
    const val CHANNEL_NAME = "习惯提醒"
    const val BODY_DEFAULT = "到时间打卡了"

    /** 稳定测试通知标识：每次发送复用同一 tag + id，新通知替换旧通知。 */
    const val TEST_NOTIFICATION_TAG = "daily_habit_test_reminder"
    const val TEST_NOTIFICATION_ID = 42001

    /** Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP */
    const val TAP_INTENT_FLAGS = 0x20000000 or 0x04000000

    enum class SoundState { DEFAULT, MUTE, CUSTOM }

    data class ChannelResolution(
        val channelId: String,
        val requestedChannelId: String,
        val soundState: SoundState,
        val fallback: Boolean,
    )

    fun normalizeSoundUri(raw: String?): String? {
        if (raw == null) return null
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return ""
        return when (trimmed.lowercase()) {
            "mute", "silent", "none", "off" -> ""
            else -> trimmed
        }
    }

    fun soundStateOf(raw: String?): SoundState {
        val normalized = normalizeSoundUri(raw)
        return when {
            normalized == null -> SoundState.DEFAULT
            normalized.isEmpty() -> SoundState.MUTE
            else -> SoundState.CUSTOM
        }
    }

    fun sha256Hex(text: String): String {
        val bytes = MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8))
        val builder = StringBuilder(bytes.size * 2)
        for (b in bytes) {
            builder.append("%02x".format(b.toInt() and 0xff))
        }
        return builder.toString()
    }

    fun channelIdFor(raw: String?): String {
        return when (soundStateOf(raw)) {
            SoundState.DEFAULT -> CHANNEL_DEFAULT
            SoundState.MUTE -> CHANNEL_MUTE
            SoundState.CUSTOM -> CHANNEL_CUSTOM_PREFIX + sha256Hex(normalizeSoundUri(raw)!!)
        }
    }

    /** 自定义声音不可用时回退系统默认渠道。 */
    fun resolveChannel(raw: String?, customSoundUsable: Boolean): ChannelResolution {
        val state = soundStateOf(raw)
        val requested = channelIdFor(raw)
        val fallback = state == SoundState.CUSTOM && !customSoundUsable
        return ChannelResolution(
            channelId = if (fallback) CHANNEL_DEFAULT else requested,
            requestedChannelId = requested,
            soundState = state,
            fallback = fallback,
        )
    }

    /** 只有系统仍可能弹出权限对话框时才允许再次申请。 */
    fun canRequestPermission(
        runtimeRequired: Boolean,
        permissionGranted: Boolean,
        requestedBefore: Boolean,
        shouldShowRationale: Boolean,
    ): Boolean = runtimeRequired && !permissionGranted &&
        (!requestedBefore || shouldShowRationale)

    /** Android 13+ 需运行时权限；低于 13 只看系统通知总开关。 */
    fun effectivePermissionStatus(
        runtimeRequired: Boolean,
        permissionGranted: Boolean,
        notificationsEnabled: Boolean,
    ): String {
        return if ((!runtimeRequired || permissionGranted) && notificationsEnabled) {
            "granted"
        } else {
            "denied"
        }
    }
}
