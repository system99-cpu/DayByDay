# DayByDay-ARCH-REFIT-001 审计报告

## 一、基线

- 分支：`main`
- HEAD：`fc23d6e`（`fix: use synced device calendar for reminder notifications`）
- 工作区：开始审计时干净；本次仅做 Stage B 列出的最小修改。
- 未覆盖或重复开发已完成功能：语言切换、打卡庆祝、数据库迁移、备份兼容性保持不变。

## 二、提醒功能实际技术路线

当前提醒路线已从 `AlarmManager` 切换为系统日历事件：

1. Flutter `ReminderSyncCoordinator` 在启动、恢复前台和仓储变化时生成习惯提醒配置快照。
2. `ReminderSchedulerService.syncConfigs` 通过 `daily_habit/reminder_scheduler` 通道把 JSON 快照传给原生。
3. `ReminderScheduler.syncConfigs` 委托 `CalendarReminderScheduler.syncConfigs`。
4. 原生端解析配置，清理本应用此前创建的提醒事件，选择或创建系统日历，为每个提醒序列创建一个带 `RRULE` 的日历事件，并添加 0 分钟 `METHOD_ALERT` 提醒。
5. 系统日历应用负责在事件时间弹出通知，不依赖本应用进程常驻。
6. 重启、时间/时区变化、应用升级由 `ReminderSystemReceiver` 调用 `rescheduleFromStore` 重建事件。

 habits 数据、提醒时间、重复次数、计划日、开始/结束日期、抑制今天等业务规则由 Flutter 数据模型和 `ReminderScheduleLogic` 负责；原生端只负责把配置转成系统日历事件。

## 三、Android 标准能力使用情况

| 能力 | 使用位置 | 状态 |
|---|---|---|
| `CalendarContract` 日历/事件/提醒 | `CalendarReminderScheduler.kt` | 主提醒触发机制 |
| `ContentResolver` | `CalendarReminderScheduler.kt` | 读写日历 |
| `NotificationManager` 通知渠道与测试通知 | `ReminderNotifications.kt` | 应用内测试通知、点击定位 |
| `POST_NOTIFICATIONS` | Manifest / `ReminderNotifications.kt` | 通知权限 |
| `READ_CALENDAR` / `WRITE_CALENDAR` | Manifest / `CalendarReminderScheduler.kt` | 日历提醒 |
| `BOOT_COMPLETED`、时间/时区/日期广播、包替换广播 | `ReminderSystemReceiver.kt` | 重建系统日历提醒 |
| `AlarmManager` | `ReminderScheduler.kt` 旧代码 | 已不再是主路线；仅保留升级兼容清理 |

## 四、重复实现与清理结果

审计确认 `ReminderScheduler.kt` 中仍保留旧 `AlarmManager` 全套实现，包括 `setAlarm`、`scheduleNextForSeries`、`pendingIntent`、`handleAlarm`。虽然 `syncConfigs` 已委托日历调度器，但旧代码会带来重复触发风险，特别是升级安装后旧闹钟可能继续触发。

Stage B 已做最小清理：

1. `CalendarReminderScheduler.reschedule` 开始时调用 `ReminderScheduler.cancelAllLegacyAlarms(context)`，清理旧版本保存的闹钟键并清空键集合。
2. `ReminderScheduler.handleAlarm` 不再显示通知或安排下一次，只取消对应遗留闹钟，避免升级后与系统日历提醒重复通知。
3. 保留 `ReminderAlarmReceiver` 作为兼容入口，防止旧 PendingIntent 目标缺失导致系统异常；它现在只执行取消。

未删除全部旧 AlarmManager 代码，原因是其中仍提供兼容方法和测试使用的通道方法；完全删除需要更大范围重构，超出本次最小整改。

## 五、提醒触发规则一致性修复

`ReminderScheduleLogic.nextInstance` 已考虑习惯的 `endDate`，但系统日历事件的 `RRULE` 原先没有 `UNTIL`，会导致重复事件在结束日期之后继续触发。

Stage B 已在 `CalendarReminderScheduler.buildRrule` 中为存在 `endDate` 的习惯追加 `UNTIL=<结束日当天 23:59:59 的 UTC 时间>`，使系统日历重复规则与应用业务规则一致。

## 六、系统日历选择与跨厂商兼容

当前策略：

1. 优先选择可见且参与同步的日历（`VISIBLE=1` 且 `SYNC_EVENTS=1`）。
2. 其次选择可见日历。
3. 最后创建本应用本地日历（`ACCOUNT_TYPE_LOCAL`）。

Honor 真机已验证：本地日历提醒不触发通知，而设备上的“Phone”日历提醒可以触发通知。当前代码已按此策略适配。

Stage B 进一步要求候选日历的 `CALENDAR_ACCESS_LEVEL >= 500`，只选择可写入事件的日历，避免选中只读日历导致创建事件失败。

跨厂商差异仍局限在 `CalendarReminderScheduler` 的日历选择逻辑中，没有侵入 Flutter 数据模型或提醒规则。华为、荣耀、小米、OPPO、vivo 的最终通知行为仍需真机验证。

## 七、权限清单与授权体验

| 权限 | 对应功能 | 必要/可选 | 申请方式 | 拒绝影响 |
|---|---|---|---|---|
| `POST_NOTIFICATIONS` | 应用测试通知、通知交互 | Android 13+ 运行时权限 | 启动时弹窗 | 测试通知不可显示；系统日历提醒仍由系统日历应用通知 |
| `READ_CALENDAR` / `WRITE_CALENDAR` | 创建和管理习惯提醒日历事件 | 必要 | 设置页申请 | 无法创建或更新系统日历提醒 |
| `RECEIVE_BOOT_COMPLETED` | 重启后重建提醒 | 必要 | 安装时授予 | 重启后提醒可能延迟到下次打开应用 |
| `SCHEDULE_EXACT_ALARM` | 旧 AlarmManager 路线兼容 | 当前主路线不再需要 | 系统设置 | 不影响当前系统日历提醒 |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | 旧后台路线兼容 | 当前主路线不再需要 | 不再申请 | 不影响当前系统日历提醒 |

授权体验调整：

1. 保留启动时通知权限提示。
2. 移除习惯编辑页的精确闹钟权限阻断弹窗，因为当前提醒不再依赖精确闹钟。
3. 移除设置页的电池优化入口和对应 Manifest 权限，因为系统日历提醒不依赖本应用后台运行。
4. 日历权限仍通过设置页集中申请和跳转系统设置。

## 八、数据、备份与未来同步边界

1. 习惯数据、打卡记录、分类、目标历史保存在 SQLite，不受提醒通知状态影响。
2. 提醒配置快照保存在原生 `SharedPreferences`，可从 Flutter 重新推送重建。
3. 系统日历事件不是唯一数据源；删除习惯或取消提醒时通过标题前缀 `至千里：` 清理本应用创建的事件。
4. 通知和闹钟状态属于设备本地状态，不进入备份。
5. 未来坚果云同步只同步习惯业务数据；每台设备根据自己的提醒配置和权限独立生成系统日历提醒。不直接同步一台设备的系统闹钟或日历事件状态。

## 九、权限与系统能力审计结论

1. 当前提醒功能已主要采用 Android 标准日历能力，不再依赖应用常驻后台。
2. 仍存在旧 AlarmManager 代码，已通过兼容清理降低重复触发风险，但尚未完全移除。
3. 精确闹钟和电池优化已不再是当前主路线的必要权限，本次移除了相关误导性入口。
4. 首次启动授权仍以通知权限为主；日历权限在设置页集中处理，符合“不伪装可选权限为必要权限”的原则。
5. 跨厂商差异仅在日历选择层，核心习惯数据模型和提醒规则未改变。
6. 对未来坚果云同步没有新增架构风险：提醒仍是各设备本地生成。

## 十、Stage C 验证

本次修改后需通过 GitHub Actions 执行：

- `flutter analyze`
- `flutter test`
- `cd android && ./gradlew :app:testDebugUnitTest --no-daemon`
- Debug/Release 构建验证

最终 Commit SHA：`aeab12d1f05e67b06947811502cb084eef376a8e`
GitHub Actions Run ID：`52222013366`（test job 与 release job 均 success）
PY