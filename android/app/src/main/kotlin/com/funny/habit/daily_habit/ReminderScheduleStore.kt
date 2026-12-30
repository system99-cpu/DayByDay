package com.funny.habit.daily_habit

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/**
 * 提醒配置与已排期序列键的本地持久化。
 *
 * 配置快照由 Flutter 层推送并整体替换；重启、升级、时间/时区变化后，
 * 原生接收器直接读取这里的快照重建闹钟，不依赖 Flutter 正在运行。
 */
object ReminderScheduleStore {
    private const val TAG = "ReminderScheduleStore"
    private const val PREFS_NAME = "daily_habit_reminder_schedule"
    private const val KEY_CONFIGS = "configs_json"
    private const val KEY_SCHEDULED_KEYS = "scheduled_series_keys"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun parseConfigs(json: String?): List<HabitReminderConfig> {
        if (json.isNullOrBlank()) return emptyList()
        return try {
            val array = JSONArray(json)
            val result = ArrayList<HabitReminderConfig>(array.length())
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val habitId = obj.optString("habitId", "")
                if (habitId.isBlank()) continue
                val weekdays = ArrayList<Int>()
                val weekdaysArray = obj.optJSONArray("weekdays")
                if (weekdaysArray != null) {
                    for (j in 0 until weekdaysArray.length()) {
                        val day = weekdaysArray.optInt(j, 0)
                        if (day in 1..7) weekdays.add(day)
                    }
                }
                val times = ArrayList<ReminderTimeSpec>()
                val timesArray = obj.optJSONArray("times")
                if (timesArray != null) {
                    for (j in 0 until timesArray.length()) {
                        val t = timesArray.optJSONObject(j) ?: continue
                        val time = t.optString("time", "").trim()
                        if (time.isEmpty()) continue
                        times.add(
                            ReminderTimeSpec(
                                time = time,
                                repeatCount = ReminderScheduleLogic.clampRepeatCount(
                                    t.optInt("repeatCount", 1),
                                ),
                                soundRepeatCount = ReminderScheduleLogic.clampRepeatCount(
                                    t.optInt("soundRepeatCount", 1),
                                ),
                            ),
                        )
                    }
                }
                val intervalDays = if (obj.has("intervalDays") && !obj.isNull("intervalDays")) {
                    obj.optInt("intervalDays")
                } else {
                    null
                }
                val soundUri = if (obj.has("soundUri") && !obj.isNull("soundUri")) {
                    obj.optString("soundUri", "")
                } else {
                    null
                }
                result.add(
                    HabitReminderConfig(
                        habitId = habitId,
                        habitName = obj.optString("habitName", ""),
                        scheduleType = obj.optString("scheduleType", "weekdays"),
                        weekdays = weekdays,
                        intervalDays = intervalDays,
                        startDate = if (obj.has("startDate") && !obj.isNull("startDate")) {
                            obj.optString("startDate", "")
                        } else {
                            null
                        },
                        endDate = if (obj.has("endDate") && !obj.isNull("endDate")) {
                            obj.optString("endDate", "")
                        } else {
                            null
                        },
                        times = times,
                        soundUri = soundUri,
                        suppressToday = obj.optBoolean("suppressToday", false),
                        calendarTitle = obj.optString("calendarTitle", ""),
                        calendarDescription = obj.optString("calendarDescription", ""),
                    ),
                )
            }
            result
        } catch (e: Exception) {
            Log.w(TAG, "解析提醒配置失败：${e.message}")
            emptyList()
        }
    }

    fun loadConfigs(context: Context): List<HabitReminderConfig> =
        parseConfigs(prefs(context).getString(KEY_CONFIGS, "[]"))

    /** 保存配置快照，返回解析后的配置列表。 */
    fun saveConfigs(context: Context, json: String): List<HabitReminderConfig> {
        val configs = parseConfigs(json)
        prefs(context).edit().putString(KEY_CONFIGS, json).apply()
        return configs
    }

    fun getScheduledKeys(context: Context): Set<String> =
        prefs(context).getStringSet(KEY_SCHEDULED_KEYS, emptySet())?.toSet() ?: emptySet()

    fun setScheduledKeys(context: Context, keys: Set<String>) {
        prefs(context).edit().putStringSet(KEY_SCHEDULED_KEYS, HashSet(keys)).apply()
    }
}
