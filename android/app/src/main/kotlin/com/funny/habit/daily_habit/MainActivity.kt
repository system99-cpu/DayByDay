package com.funny.habit.daily_habit

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "daily_habit/reminder_sound"
    private val schedulerChannelName = "daily_habit/reminder_scheduler"
    private val requestCodePick = 4201
    private val requestCodeNotification = 4202
    private val requestCodeCalendar = 4203

    private var pendingResult: MethodChannel.Result? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingCalendarPermissionResult: MethodChannel.Result? = null
    private var previewRingtone: Ringtone? = null
    private lateinit var notifications: ReminderNotifications
    private var schedulerChannel: MethodChannel? = null
    private var pendingReminderHabitId: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        notifications = ReminderNotifications(applicationContext, this)
        // 冷启动来自提醒通知时，先记录待打开的 habitId，等 Flutter 拉取。
        val launchIntent = intent
        ReminderScheduler.pendingTapHabitId(launchIntent)?.let {
            pendingReminderHabitId = it
            launchIntent?.removeExtra(ReminderNotifications.EXTRA_REMINDER_HABIT_ID)
        }
        configureSchedulerChannel(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickNotificationSound" -> {
                        pendingResult = result
                        val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                        intent.putExtra(
                            RingtoneManager.EXTRA_RINGTONE_TYPE,
                            RingtoneManager.TYPE_NOTIFICATION,
                        )
                        intent.putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                        intent.putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, true)
                        val defaultUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        intent.putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, defaultUri)
                        val current = call.argument<String>("currentUri")
                        if (!current.isNullOrEmpty() && current != "mute" &&
                            current != "silent" && current != "none" && current != "off"
                        ) {
                            try {
                                intent.putExtra(
                                    RingtoneManager.EXTRA_RINGTONE_EXISTING_URI,
                                    Uri.parse(current),
                                )
                            } catch (_: Exception) {
                            }
                        }
                        try {
                            startActivityForResult(intent, requestCodePick)
                        } catch (e: Exception) {
                            pendingResult = null
                            result.error("picker_failed", e.message, null)
                        }
                    }

                    "playPreview" -> {
                        val uriArg = call.argument<String>("uri")
                        val ok = playPreview(uriArg)
                        result.success(ok)
                    }

                    "stopPreview" -> {
                        stopPreview()
                        result.success(null)
                    }

                    "validateSoundUri" -> {
                        val uriArg = call.argument<String>("uri")
                        result.success(validateSoundUri(uriArg))
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun configureSchedulerChannel(flutterEngine: FlutterEngine) {
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, schedulerChannelName)
        schedulerChannel = channel
        channel
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getNotificationPermissionStatus" -> {
                        result.success(notifications.permissionStatus())
                    }

                    "requestNotificationPermission" -> {
                        if (!notifications.shouldRequestRuntimePermission()) {
                            result.success(notifications.permissionStatus())
                        } else if (pendingPermissionResult != null) {
                            result.error(
                                "request_in_progress",
                                "已有通知权限申请正在进行",
                                null,
                            )
                        } else {
                            pendingPermissionResult = result
                            notifications.markPermissionRequested()
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                requestCodeNotification,
                            )
                        }
                    }

                    "openNotificationSettings" -> {
                        result.success(notifications.openNotificationSettings())
                    }

                    "createNotificationChannel" -> {
                        val soundUri = call.argument<String>("soundUri")
                        result.success(notifications.ensureChannel(soundUri))
                    }

                    "showTestNotification" -> {
                        val title = call.argument<String>("title")
                        val body = call.argument<String>("body")
                        val soundUri = call.argument<String>("soundUri")
                        result.success(
                            notifications.showTestNotification(title, body, soundUri),
                        )
                    }

                    "cancelTestNotification" -> {
                        result.success(notifications.cancelTestNotification())
                    }

                    "syncReminderConfigs" -> {
                        val configs = call.argument<String>("configs") ?: "[]"
                        result.success(
                            try {
                                ReminderScheduler.syncConfigs(applicationContext, configs).toMap()
                            } catch (e: Exception) {
                                mapOf(
                                    "status" to "error",
                                    "message" to (e.message ?: "同步提醒配置失败"),
                                )
                            },
                        )
                    }

                    "getExactAlarmStatus" -> {
                        result.success(ReminderScheduler.exactAlarmStatus(applicationContext))
                    }

                    "openExactAlarmSettings" -> {
                        result.success(
                            ReminderScheduler.openExactAlarmSettings(applicationContext, this@MainActivity),
                        )
                    }

                    "getCalendarPermissionStatus" -> {
                        result.success(CalendarReminderScheduler.permissionStatus(applicationContext))
                    }

                    "requestCalendarPermission" -> {
                        if (pendingCalendarPermissionResult != null) {
                            result.error("request_in_progress", "已有日历权限申请正在进行", null)
                        } else {
                            pendingCalendarPermissionResult = result
                            requestPermissions(
                                arrayOf(
                                    Manifest.permission.READ_CALENDAR,
                                    Manifest.permission.WRITE_CALENDAR,
                                ),
                                requestCodeCalendar,
                            )
                        }
                    }

                    "openCalendarSettings" -> {
                        result.success(CalendarReminderScheduler.openSettings(applicationContext))
                    }

                    "getBatteryOptimizationStatus" -> {
                        result.success(ReminderScheduler.batteryOptimizationStatus(applicationContext))
                    }

                    "openBatteryOptimizationSettings" -> {
                        result.success(
                            ReminderScheduler.openBatteryOptimizationSettings(applicationContext, this@MainActivity),
                        )
                    }

                    "getPendingReminderTap" -> {
                        val id = pendingReminderHabitId
                        pendingReminderHabitId = null
                        result.success(if (id == null) null else mapOf("habitId" to id))
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val habitId = ReminderScheduler.pendingTapHabitId(intent) ?: return
        intent.removeExtra(ReminderNotifications.EXTRA_REMINDER_HABIT_ID)
        pendingReminderHabitId = habitId
        // Flutter 已运行时立即通知；尚未就绪时由 getPendingReminderTap 取走。
        schedulerChannel?.invokeMethod("onReminderTap", mapOf("habitId" to habitId))
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == requestCodeNotification) {
            val result = pendingPermissionResult
            pendingPermissionResult = null
            result?.success(notifications.permissionStatus())
            return
        }
        if (requestCode != requestCodeCalendar) return
        val result = pendingCalendarPermissionResult
        pendingCalendarPermissionResult = null
        result?.success(CalendarReminderScheduler.permissionStatus(applicationContext))
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != requestCodePick) return
        val result = pendingResult
        pendingResult = null
        if (result == null) return

        if (resultCode != Activity.RESULT_OK) {
            // 用户取消：不改变原设置。
            result.success(null)
            return
        }

        val picked = data?.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        val defaultUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

        // 系统默认判定：既比较 Uri 对象，也比较字符串形式，
        // 兼容部分机型返回不同但等价的 URI 表示。
        val isDefault = picked != null && defaultUri != null &&
            (picked == defaultUri || picked.toString() == defaultUri.toString())

        val uriString: String? = when {
            picked == null -> "" // 静音哨兵
            isDefault -> null // 系统默认
            else -> picked.toString()
        }

        val name: String = when {
            picked == null -> "静音"
            isDefault -> "系统默认"
            else -> RingtoneManager.getRingtone(this, picked)?.getTitle(this)
                ?: picked.toString()
        }

        val payload = hashMapOf<String, Any?>(
            "uri" to uriString,
            "name" to name,
        )
        result.success(payload)
    }

    private fun playPreview(uriArg: String?): Boolean {
        stopPreview()
        val normalized = uriArg?.trim()
        if (normalized.isNullOrEmpty() || normalized == "mute" ||
            normalized == "silent" || normalized == "none" ||
            normalized == "off"
        ) {
            // 静音：不播放。
            return true
        }
        val uri = if (normalized == null) {
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        } else {
            try {
                Uri.parse(normalized)
            } catch (_: Exception) {
                return false
            }
        } ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

        return try {
            val ringtone = RingtoneManager.getRingtone(this, uri)
                ?: RingtoneManager.getRingtone(
                    this,
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                )
            if (ringtone == null) return false
            previewRingtone = ringtone
            ringtone.play()
            true
        } catch (_: Exception) {
            previewRingtone = null
            false
        }
    }

    private fun stopPreview() {
        try {
            previewRingtone?.stop()
        } catch (_: Exception) {
        }
        previewRingtone = null
    }

    private fun validateSoundUri(uriArg: String?): Boolean {
        val normalized = uriArg?.trim()
        if (normalized.isNullOrEmpty() || normalized == "mute" ||
            normalized == "silent" || normalized == "none" ||
            normalized == "off"
        ) {
            return true
        }
        return try {
            val uri = Uri.parse(normalized)
            RingtoneManager.getRingtone(this, uri) != null
        } catch (_: Exception) {
            false
        }
    }
}