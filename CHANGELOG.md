# CHANGELOG

## [未发布] - 2026-12-24

### 修复

- 红圈健康监测崩溃预防（防御性修改，不改产品规则、权限、Service、Manifest）：
  - `OverlayForegroundService.onDestroy()` 注销广播包裹 `runCatching`；`buildNotification()` 字符串资源读取异常时回退默认文案
  - `NavigationNotificationListener.onListenerConnected()` 异常捕获拓宽为 `Exception`，`activeNotifications` 增加空值保护；`onDestroy()` 增加 `destroying` 守卫，防止内部回调误置断开故障
  - `CommunicationBridge.hasPendingTicker()` 改为内部布尔标志跟踪，替代 `handler.hasCallbacks()`

### 文档

- 新增 `docs/DBD-HEALTH-MONITOR_INSTALL_AND_SELF_TEST.md`：红圈安装与自测文档（T1–T10）
- 新增 `HANDOFF.md`：记录本次修复与交接状态

### 测试

- 修正 `OverlayForegroundServiceModeTest`、`NavigationNotificationListenerTest`、`CommunicationBridgeLifecycleTest`、`HealthMonitorSuspendTest` 共 4 个失败用例
- Android JVM 单元测试 182 个全部通过（`:app:testDebugUnitTest`，`BUILD SUCCESSFUL`）；真机/模拟器场景待验证

## [1.0.0] - 2026-12-21

### 新增

- Flutter Android 工程骨架：今日、日历、统计、设置四个主页面与习惯编辑页
- 习惯管理：名称、图标、颜色、每周频率（每天/工作日/周末/自定义）、提醒时间、备注、归档、软删除
- 打卡：一键打卡/撤销、按日期补卡、当日完成进度
- 日历视图：月历完成度着色、按月切换、月度完成统计、当日明细
- 统计：本月完成率、近 14 天完成趋势柱状图、习惯连续/最长连续天数
- 数据层：SQLite 三张表（`habits` / `check_ins` / `meta`），DAO + 事务 + 串行写入队列
- 同步预留字段：独立 UUID、`created_at`、`updated_at`、`rev`、`dirty`、`deleted_at`；打卡记录 `UNIQUE (habit_id, date)` 与 tombstone
- 备份：JSON 信封 v2 导出与整库恢复，兼容 v1 格式导入
- 旧版 SharedPreferences 数据一次性自动迁移（事务内完成、失败回滚、可重复执行、旧 key 保留）
- 单元测试 6 个：打卡/连续天数/备份往返、旧数据迁移、损坏数据处理、事务回滚、v2/v1 恢复与合并接口未启用

### 变更

- 存储层由 SharedPreferences JSON 迁移至 SQLite
- `HabitRepository` 写操作与备份接口改为异步，`mergeFromRemote` 仅保留接口未实现

### 工程管理

- 项目从 `MonkeyCode` 根目录迁移至 `Developer/Projects/DayByDay`，建立独立 Git 仓库
- Android 桌面显示名称改为「至千里」（applicationId 未变更）
- 建立项目命名与目录规范 `docs/PROJECT_CONVENTIONS.md`
- 旧目录归档至 `Developer/Archives/MonkeyCode_Archive_20261221`
