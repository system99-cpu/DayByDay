# 技术架构说明（ARCHITECTURE）

## 1. 总体架构

- 框架：Flutter 3.47.0，Android 优先。
- 语言：Dart 3.13.0。
- 状态管理：Provider。
- 本地数据库：SQLite（sqflite），schema v4。
- 数据访问：DAO + Repository，异步事务，串行写入队列。
- Android 原生接口：MethodChannel（`daily_habit/reminder_scheduler`）。

## 2. 目录结构

```
lib/
  db/          # 数据库、DAO、迁移、备份编解码
  models/      # 数据模型
  pages/       # 页面
  services/    # 业务服务（提醒、备份文件、声音）
  state/       # 状态管理（HabitRepository）
  storage/     # 旧版 SharedPreferences 读取
  utils/       # 工具函数
  widgets/     # 可复用组件
  l10n/        # 国际化
android/
  app/src/main/kotlin/.../daily_habit/  # 原生提醒调度
test/          # Dart 测试
docs/          # 文档
```

## 3. 数据层

- `AppDatabase`：SQLite 连接与 schema 版本管理。
- `HabitDao`：habits/categories/check_ins/habit_target_history/meta 五张表 CRUD。
- `Migrator`：SharedPreferences → SQLite 一次性迁移。
- `backup_codec.dart`：JSON 信封 v2 导出/导入，兼容 v1。

## 4. 业务逻辑层

- `HabitRepository`：聚合数据访问，通知监听器，写操作自增 rev。
- `ReminderPlan`：提醒计划计算逻辑。
- `ReminderSyncCoordinator`：监听仓储变化与生命周期，推送配置快照给原生。

## 5. 提醒实现

### 当前路线（系统日历事件）

1. Flutter `ReminderSyncCoordinator` 生成习惯提醒配置快照。
2. `ReminderSchedulerService.syncConfigs` 通过 MethodChannel 传给原生。
3. `ReminderScheduler.syncConfigs` 委托 `CalendarReminderScheduler.syncConfigs`。
4. 原生端：解析配置 → 清理旧事件 → 选择/创建系统日历 → 创建带 `RRULE` 的日历事件 + 0 分钟提醒。
5. 系统日历应用负责通知触发。
6. `ReminderSystemReceiver` 处理重启、时间/时区变化、升级后的重建。

### 旧 AlarmManager 代码

- `ReminderScheduler.kt` 仍保留旧 AlarmManager 实现（`setAlarm`、`scheduleNextForSeries` 等）。
- 仅作为升级兼容清理：`cancelAllLegacyAlarms` 清理旧闹钟，`handleAlarm` 只取消遗留闹钟。
- 主提醒路线已切换为系统日历事件，AlarmManager 不再作为主调度机制。

### 权限边界

- 至千里的日历读写权限：创建和管理提醒事件。
- 至千里的通知权限：应用自身的测试通知等功能。
- 日历应用的通知与声音：由系统日历应用管理。
- 至千里的打卡成功音效与日历提醒声音是两回事；自定义声音不控制日历事件提醒。

### 原生模块

| 文件 | 职责 |
|---|---|
| `CalendarReminderScheduler.kt` | 系统日历事件创建/清理/重建 |
| `ReminderScheduler.kt` | 门面，委托日历调度；遗留闹钟清理 |
| `ReminderSystemReceiver.kt` | 系统事件恢复提醒 |
| `ReminderAlarmReceiver.kt` | 兼容入口（仅取消遗留闹钟） |
| `ReminderNotifications.kt` | 应用内测试通知、点击定位 |
| `ReminderScheduleLogic.kt` | 提醒排期逻辑（Kotlin） |
| `ReminderScheduleStore.kt` | 提醒配置存储 |

## 6. 国际化

- `app_localizations.dart` + `l10n_text.dart`。
- Material localization delegates 已接入。
- 中英文切换持久化。

## 7. 数据导入导出

- 备份：JSON 信封 v2，导出到指定目录。
- 恢复：整库恢复，预检，兼容 v1。
- 文件服务：`backup_file_service.dart`。

## 8. 数据库版本与迁移

- 当前版本：4（`AppDatabase.version = 4`）。
- 迁移：`onUpgrade` 处理 v1→v2→v3→v4。
- 旧版 SharedPreferences 通过 `Migrator` 一次性迁移。

## 9. 关键模块关系

```
HabitRepository (state)
  ├── HabitDao (db)
  ├── ReminderSyncCoordinator (services)
  │     └── ReminderSchedulerService (MethodChannel)
  │           └── CalendarReminderScheduler (Kotlin)
  └── BackupCodec (db)
```

## 10. 未实施

- 坚果云 WebDAV 同步（设计中）。
- iOS 支持。