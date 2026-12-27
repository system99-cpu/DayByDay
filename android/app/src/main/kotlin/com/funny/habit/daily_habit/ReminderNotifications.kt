package com.funny.habit.daily_habit

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.util.Log

/**
 * Android 通知基础设施：权限状态、通知渠道、测试通知展示与取消。
 * 本阶段仅提供底层能力，不包含 AlarmManager 调度。
 */
class ReminderNotifications(
    private val context: Context,
    private val activity: Activity? = null,
) {
    private val notificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun permissionStatus(): Map<String, Any?> {
        val runtimeRequired = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        val permissionGranted = hasRuntimePermission()
        val notificationsEnabled = notificationManager.areNotificationsEnabled()
        val requestedBefore = prefs.getBoolean(KEY_PERMISSION_REQUESTED, false)
        val shouldShowRationale = shouldShowRationale()
        return mapOf(
            "platform" to "android",
            "sdkInt" to Build.VERSION.SDK_INT,
            "status" to ReminderNotificationLogic.effectivePermissionStatus(
                runtimeRequired,
                permissionGranted,
                notificationsEnabled,
            ),
            "runtimePermissionRequired" to runtimeRequired,
            "permissionGranted" to permissionGranted,
            "notificationsEnabled" to notificationsEnabled,
            "permissionRequestedBefore" to requestedBefore,
            "shouldShowRequestPermissionRationale" to shouldShowRationale,
            "canRequestPermission" to ReminderNotificationLogic.canRequestPermission(
                runtimeRequired,
                permissionGranted,
                requestedBefore,
                shouldShowRationale,
            ),
        )
    }

    /** 是否应弹出系统运行时权限对话框：Android 13+、尚未授权，且系统仍可能弹窗。 */
    fun shouldRequestRuntimePermission(): Boolean =
        ReminderNotificationLogic.canRequestPermission(
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU,
            hasRuntimePermission(),
            prefs.getBoolean(KEY_PERMISSION_REQUESTED, false),
            shouldShowRationale(),
        )

    private fun shouldShowRationale(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return false
        return try {
            activity?.shouldShowRequestPermissionRationale(
                Manifest.permission.POST_NOTIFICATIONS,
            ) ?: false
        } catch (_: Exception) {
            false
        }
    }

    fun markPermissionRequested() {
        prefs.edit().putBoolean(KEY_PERMISSION_REQUESTED, true).apply()
    }

    private fun hasRuntimePermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    fun openNotificationSettings(): Map<String, Any?> {
        val packageUri = Uri.parse("package:${context.packageName}")
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(packageUri)
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            mapOf("status" to "success", "opened" to true)
        } catch (e: Exception) {
            Log.w(TAG, "打开通知设置失败，尝试应用详情页：${e.message}")
            return try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(packageUri)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(fallback)
                mapOf("status" to "success", "opened" to true)
            } catch (e2: Exception) {
                Log.e(TAG, "打开系统设置失败：${e2.message}")
                mapOf(
                    "status" to "error",
                    "opened" to false,
                    "message" to (e2.message ?: "无法打开系统通知设置"),
                )
            }
        }
    }

    /** 创建或复用渠道；已存在的渠道不删除、不修改声音与重要性。 */
    fun ensureChannel(rawSoundUri: String?): Map<String, Any?> {
        val normalized = ReminderNotificationLogic.normalizeSoundUri(rawSoundUri)
        val state = ReminderNotificationLogic.soundStateOf(rawSoundUri)
        val customUsable = state != ReminderNotificationLogic.SoundState.CUSTOM ||
            isSoundUriUsable(normalized)
        val resolution = ReminderNotificationLogic.resolveChannel(rawSoundUri, customUsable)
        val diagnostic = if (resolution.fallback) {
            "custom_sound_unusable:${resolution.requestedChannelId}"
        } else {
            null
        }
        if (diagnostic != null) {
            Log.w(TAG, "自定义提醒声音不可用，回退系统默认声音：$normalized")
        }

        val base = hashMapOf<String, Any?>(
            "channelId" to resolution.channelId,
            "requestedChannelId" to resolution.requestedChannelId,
            "soundState" to resolution.soundState.name.lowercase(),
            "fallback" to resolution.fallback,
            "diagnostic" to diagnostic,
        )

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            base["status"] = if (resolution.fallback) "fallback" else "success"
            base["created"] = false
            return base
        }

        var created = false
        return try {
            if (notificationManager.getNotificationChannel(resolution.channelId) == null) {
                val channel = buildChannel(resolution, normalized)
                notificationManager.createNotificationChannel(channel)
                created = true
            }
            base["status"] = if (resolution.fallback) "fallback" else "success"
            base["created"] = created
            base
        } catch (e: Exception) {
            Log.e(TAG, "创建提醒通知渠道失败：${e.message}")
            base["status"] = "error"
            base["created"] = created
            base["message"] = e.message ?: "创建通知渠道失败"
            base
        }
    }

    private fun buildChannel(
        resolution: ReminderNotificationLogic.ChannelResolution,
        normalizedUri: String?,
    ): NotificationChannel {
        val importance = NotificationManager.IMPORTANCE_HIGH
        val state = resolution.soundState
        return when {
            resolution.fallback || state == ReminderNotificationLogic.SoundState.DEFAULT ->
                NotificationChannel(
                    resolution.channelId,
                    ReminderNotificationLogic.CHANNEL_NAME,
                    importance,
                ).apply {
                    setSound(
                        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                        notificationAudioAttributes(),
                    )
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }

            state == ReminderNotificationLogic.SoundState.MUTE ->
                NotificationChannel(
                    resolution.channelId,
                    ReminderNotificationLogic.CHANNEL_NAME,
                    importance,
                ).apply {
                    setSound(null, null)
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }

            else ->
                NotificationChannel(
                    resolution.channelId,
                    ReminderNotificationLogic.CHANNEL_NAME,
                    importance,
                ).apply {
                    setSound(Uri.parse(normalizedUri), notificationAudioAttributes())
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
        }
    }

    private fun notificationAudioAttributes(): AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

    private fun isSoundUriUsable(normalized: String?): Boolean {
        if (normalized.isNullOrBlank()) return false
        return try {
            val uri = Uri.parse(normalized)
            if (uri.scheme.isNullOrBlank()) return false
            val descriptor = try {
                context.contentResolver.openAssetFileDescriptor(uri, "r")
            } catch (_: Exception) {
                null
            }
            if (descriptor != null) {
                descriptor.close()
                true
            } else {
                RingtoneManager.getRingtone(context, uri) != null
            }
        } catch (_: Exception) {
            false
        }
    }

    fun showTestNotification(
        title: String?,
        body: String?,
        rawSoundUri: String?,
    ): Map<String, Any?> {
        val status = permissionStatus()
        if (status["status"] != "granted") {
            return mapOf(
                "status" to "permission_denied",
                "message" to "通知权限未开启，无法显示通知",
                "notificationId" to ReminderNotificationLogic.TEST_NOTIFICATION_ID,
            )
        }
        val channelResult = ensureChannel(rawSoundUri)
        if (channelResult["status"] == "error") {
            return mapOf(
                "status" to "error",
                "message" to channelResult["message"],
                "channelId" to channelResult["channelId"],
            )
        }
        val channelId = channelResult["channelId"] as String
        val normalized = ReminderNotificationLogic.normalizeSoundUri(rawSoundUri)
        val state = ReminderNotificationLogic.soundStateOf(rawSoundUri)

        return try {
            val resolvedTitle = title?.takeIf { it.isNotBlank() } ?: "至千里"
            val resolvedBody =
                body?.takeIf { it.isNotBlank() } ?: ReminderNotificationLogic.BODY_DEFAULT
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, channelId)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context).apply {
                    setPriority(Notification.PRIORITY_HIGH)
                    when (state) {
                        ReminderNotificationLogic.SoundState.DEFAULT ->
                            setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))
                        ReminderNotificationLogic.SoundState.MUTE -> setSound(null)
                        ReminderNotificationLogic.SoundState.CUSTOM ->
                            if (!normalized.isNullOrEmpty()) setSound(Uri.parse(normalized))
                    }
                }
            }
            val notification = builder
                .setSmallIcon(R.drawable.ic_stat_reminder)
                .setContentTitle(resolvedTitle)
                .setContentText(resolvedBody)
                .setContentIntent(tapPendingIntent())
                .setAutoCancel(true)
                .setWhen(System.currentTimeMillis())
                .setShowWhen(true)
                .build()
            notificationManager.notify(
                ReminderNotificationLogic.TEST_NOTIFICATION_TAG,
                ReminderNotificationLogic.TEST_NOTIFICATION_ID,
                notification,
            )
            mapOf(
                "status" to "success",
                "channelId" to channelId,
                "requestedChannelId" to channelResult["requestedChannelId"],
                "fallback" to channelResult["fallback"],
                "diagnostic" to channelResult["diagnostic"],
                "notificationId" to ReminderNotificationLogic.TEST_NOTIFICATION_ID,
                "notificationTag" to ReminderNotificationLogic.TEST_NOTIFICATION_TAG,
            )
        } catch (e: SecurityException) {
            Log.e(TAG, "显示测试通知被拒绝：${e.message}")
            mapOf(
                "status" to "permission_denied",
                "message" to (e.message ?: "通知权限未开启，无法显示通知"),
            )
        } catch (e: Exception) {
            Log.e(TAG, "显示测试通知失败：${e.message}")
            mapOf(
                "status" to "error",
                "message" to (e.message ?: "显示通知失败"),
            )
        }
    }

    private fun tapPendingIntent(): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = ReminderNotificationLogic.TAP_INTENT_FLAGS
        }
        return PendingIntent.getActivity(
            context,
            ReminderNotificationLogic.TEST_NOTIFICATION_ID,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /**
     * 主动播放提醒声音与振动，避免系统把通知降级为静音时用户完全无感知。
     * 由 AlarmManager 触发时调用，不依赖通知渠道的重要性设置。
     */
    fun playReminderAlert(rawSoundUri: String?, repeatCount: Int = 1) {
        try {
            val normalized = ReminderNotificationLogic.normalizeSoundUri(rawSoundUri)
            val state = ReminderNotificationLogic.soundStateOf(rawSoundUri)
            val uri = when (state) {
                ReminderNotificationLogic.SoundState.MUTE -> null
                ReminderNotificationLogic.SoundState.DEFAULT ->
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                else -> if (normalized.isNullOrBlank()) {
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                } else {
                    Uri.parse(normalized)
                }
            }
            if (state != ReminderNotificationLogic.SoundState.MUTE && uri != null) {
                val count = repeatCount.coerceIn(1, 3)
                Thread {
                    try {
                        for (i in 0 until count) {
                            val ringtone = RingtoneManager.getRingtone(context, uri)
                            ringtone?.play()
                            if (i < count - 1) Thread.sleep(1400L)
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "播放提醒声音失败：${e.message}")
                    }
                }.start()
            }
        } catch (e: Exception) {
            Log.w(TAG, "解析提醒声音失败：${e.message}")
        }
        // 振动：部分 ROM 默认不振，主动触发一次短振动。
        try {
            val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            if (vibrator != null && vibrator.hasVibrator()) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vibrator.vibrate(
                        VibrationEffect.createOneShot(600, VibrationEffect.DEFAULT_AMPLITUDE),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    vibrator.vibrate(600)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "触发振动失败：${e.message}")
        }
    }

    /**
     * 显示习惯定时提醒：标题为习惯名称，点击通知打开应用并定位到该习惯。
     */
    fun showHabitReminder(
        habitId: String,
        habitName: String,
        seriesKey: String,
        rawSoundUri: String?,
    ): Map<String, Any?> {
        val status = permissionStatus()
        if (status["status"] != "granted") {
            return mapOf(
                "status" to "permission_denied",
                "message" to "通知权限未开启，无法显示提醒",
            )
        }
        val channelResult = ensureChannel(rawSoundUri)
        if (channelResult["status"] == "error") {
            return mapOf(
                "status" to "error",
                "message" to channelResult["message"],
                "channelId" to channelResult["channelId"],
            )
        }
        val channelId = channelResult["channelId"] as String
        val notificationId = ReminderScheduleLogic.notificationIdFor(seriesKey)
        return try {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = ACTION_OPEN_HABIT_REMINDER
                putExtra(EXTRA_REMINDER_HABIT_ID, habitId)
                flags = ReminderNotificationLogic.TAP_INTENT_FLAGS
            }
            val contentIntent = PendingIntent.getActivity(
                context,
                notificationId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, channelId)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context).apply {
                    setPriority(Notification.PRIORITY_HIGH)
                }
            }
            val title = habitName.trim().ifEmpty { "至千里" }
            val notification = builder
                .setSmallIcon(R.drawable.ic_stat_reminder)
                .setContentTitle(title)
                .setContentText(ReminderNotificationLogic.BODY_DEFAULT)
                .setContentIntent(contentIntent)
                .setAutoCancel(true)
                .setWhen(System.currentTimeMillis())
                .setShowWhen(true)
                .setCategory(Notification.CATEGORY_REMINDER)
                .build()
            notificationManager.notify(TAG_HABIT_REMINDER, notificationId, notification)
            mapOf(
                "status" to "success",
                "notificationId" to notificationId,
                "channelId" to channelId,
            )
        } catch (e: SecurityException) {
            Log.e(TAG, "显示习惯提醒被拒绝：${e.message}")
            mapOf("status" to "permission_denied", "message" to (e.message ?: "通知权限未开启"))
        } catch (e: Exception) {
            Log.e(TAG, "显示习惯提醒失败：${e.message}")
            mapOf("status" to "error", "message" to (e.message ?: "显示提醒失败"))
        }
    }

    fun cancelTestNotification(): Map<String, Any?> {
        return try {
            notificationManager.cancel(
                ReminderNotificationLogic.TEST_NOTIFICATION_TAG,
                ReminderNotificationLogic.TEST_NOTIFICATION_ID,
            )
            mapOf(
                "status" to "success",
                "cancelled" to true,
                "notificationId" to ReminderNotificationLogic.TEST_NOTIFICATION_ID,
            )
        } catch (e: Exception) {
            Log.e(TAG, "取消测试通知失败：${e.message}")
            mapOf(
                "status" to "error",
                "cancelled" to false,
                "message" to (e.message ?: "取消通知失败"),
            )
        }
    }

    companion object {
        private const val TAG = "ReminderNotifications"
        private const val TAG_HABIT_REMINDER = "daily_habit_habit_reminder"
        private const val ACTION_OPEN_HABIT_REMINDER =
            "com.funny.habit.daily_habit.action.OPEN_HABIT_REMINDER"
        const val EXTRA_REMINDER_HABIT_ID = "daily_habit_reminder_habit_id"
        private const val PREFS_NAME = "daily_habit_notifications"
        private const val KEY_PERMISSION_REQUESTED = "post_notifications_requested"
    }
}
