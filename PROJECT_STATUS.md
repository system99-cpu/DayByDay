# PROJECT STATUS

- 项目：至千里 / DayByDay
- 日期：2026-12-28
- 当前 Git 基线：`main` 分支，HEAD `7d475e3`（merge: integrate origin/main）
- 当前版本：1.1.1+12
- 数据库 schema 版本：4（`AppDatabase.version = 4`）
- Android applicationId：`com.funny.habit.daily_habit`
- Android 桌面显示名：至千里

## 状态定义

本项目严格区分三种状态：

- **代码完成**：功能代码已写入仓库。
- **自动化测试通过**：`flutter analyze`、`flutter test`、Android 单元测试在 CI 中通过。
- **真机验收通过**：在真实 Android 设备上完成人工验收。

三者不等价。本文档分别标注。

## 最近完成的功能（代码完成 + 自动化测试通过）

- UX-1：首页布局及分类导航
- UX-2：多次打卡、目标历史及撤销
- UX-3：习惯编辑及设置
- UX-4：系统声音选择和试听
- UX-5：交互体验改进
- UX-6：定时提醒（系统日历事件方案）
- UX-7：中英文切换及小红花庆祝
- 备份导出到指定目录及数据恢复
- 正式签名及云端构建体系
- ARCH-REFIT-001：系统原生能力复用与授权体验整改（Stage A/B 完成）

## 提醒功能（UX-6）详细状态

### 实现路线

提醒后端从 AlarmManager 切换为 Android 系统日历事件：

1. Flutter `ReminderSyncCoordinator` 在启动、恢复前台和仓储变化时生成习惯提醒配置快照。
2. `ReminderSchedulerService.syncConfigs` 通过 `daily_habit/reminder_scheduler` 通道把 JSON 快照传给原生。
3. `ReminderScheduler.syncConfigs` 委托 `CalendarReminderScheduler.syncConfigs`。
4. 原生端解析配置，清理本应用此前创建的提醒事件，选择或创建系统日历，为每个提醒序列创建带 `RRULE` 的日历事件，并添加 0 分钟提醒。
5. 系统日历应用负责在事件时间弹出通知，不依赖本应用进程常驻。
6. 重启、时间/时区变化、应用升级由 `ReminderSystemReceiver` 调用 `rescheduleFromStore` 重建事件。

### 已完成（代码 + 自动化测试）

- `CalendarReminderScheduler.kt`：创建/查找日历、按习惯配置生成重复事件与 0 分钟提醒、重建时清理旧事件、存储日历 ID/事件 ID。
- 优先使用可见且同步的日历（如 Honor 的 Phone 日历），按标题前缀 `至千里：` 清理旧提醒事件。
- 重复提醒和计划日期处理。
- 达标取消及撤销后的重新安排。
- 系统重启、时间变化及升级后的恢复（`ReminderSystemReceiver`）。
- Android 单元测试通过（CI Run `52223626383`）。

### 待真机验收

- HONOR 真机通知验收：安装新 APK，授予日历权限，设置 2–3 分钟后的提醒，关闭应用，检查系统日历事件与通知声音。
- 华为/荣耀/小米/OPPO/vivo 最终通知行为验证。

### 旧 AlarmManager 代码状态

旧 `AlarmManager` 代码仍保留在 `ReminderScheduler.kt` 中，但仅作为升级兼容清理用途：`cancelAllLegacyAlarms` 清理旧版本保存的闹钟，`handleAlarm` 只取消遗留闹钟，不再显示通知。主提醒路线已切换为系统日历事件。

### 日历应用通知配置说明

日历应用自身的通知权限、声音和提醒配置属于 Android 系统及日历应用范围，不属于至千里的开发任务。

## 坚果云同步状态

- 已完成：WebDAV 技术调查与同步架构设计（`docs/ZQL-NEXT-002_NUTSTORE_SYNC_DESIGN.md`）。
- 未完成：同步代码未实施；数据库结构未变更。
- 仍需审查：数据合并、设备身份、冲突处理、墓碑、加密方案。
- 未经用户批准，不得修改同步相关数据库结构或开始同步开发。

## 备份功能

- 标记为已完成用户验收。
- 不再列为待开发项目。

## 已通过自动化测试的功能

- `flutter analyze`：通过
- `flutter test`：通过（CI）
- `cd android && ./gradlew :app:testDebugUnitTest`：通过（CI）
- Release APK 构建与签名校验：通过（CI）

## 已通过真机验收的功能

- UX-1 至 UX-5、UX-7：M3 验收有条件通过。
- 备份导出与导入：用户验收通过。
- 系统日历提醒：Honor Phone 日历可触发通知（已验证）。

## 待真机验收的功能

- UX-6 提醒通知最终验收（HONOR 设备）。
- ARCH-REFIT-001 真机验证。

## 尚未开发的功能

- 坚果云多设备同步（设计完成，代码未实施）。
- iOS 支持（无 iOS 工程）。
- 文件选择器备份导出/导入（当前通过文本复制粘贴）。

## 当前技术风险

- 提醒通知依赖系统日历应用，不同品牌设备行为可能不同。
- 提醒事件使用日历应用默认通知声音，不能完全复用应用自定义声音。
- 本地无 Java，Android 单元测试依赖 GitHub Actions。
- HANDOFF.md 内容为其他项目（红圈健康监测）遗留，与本项目无关，待清理确认。

## 下一阶段开发任务

1. 用户安装新 APK 并完成提醒真机验收。
2. 用户确认坚果云设计报告第 10 节后，按阶段 0→4 开发同步。
3. 继续 DBD-GITHUB-READY-001 文档与云端开发准备。