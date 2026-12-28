# 至千里 · DayByDay

> 不积跬步，无以至千里

面向 Android 的个人习惯打卡应用，本地优先、零运维、无需自建服务器。

- 中文产品名称：至千里
- 英文产品名称：DayByDay
- 产品理念：不积跬步，无以至千里
- 当前版本：1.1.1+12
- Android 包名：`com.funny.habit.daily_habit`

## 产品定位

个人习惯管理工具：创建习惯、每日打卡、查看日历与统计、习惯提醒、数据备份与恢复。当前阶段以可靠的本地数据为基础。提醒通过 Android 系统日历事件触发，不依赖应用进程常驻。多端同步（坚果云 WebDAV）已完成调研与设计，尚未实施。

## 技术栈

| 项目 | 选择 |
|---|---|
| 开发框架 | Flutter 3.47.0（Android 优先） |
| 语言 | Dart 3.13.0 |
| 状态管理 | Provider |
| 本地数据库 | SQLite（`sqflite`，schema v4） |
| 数据访问 | DAO + Repository（异步事务，串行写入队列） |
| 标识 | `uuid` v4 |
| 备份格式 | JSON 信封 v2（兼容 v1 导入） |
| 提醒 | Android 系统日历事件（`CalendarContract`） |
| 未来同步 | 坚果云 WebDAV（设计中，未实施） |

## 核心功能

- 今日页：习惯卡片、一键打卡/撤销、日期切换补卡、当日完成进度
- 习惯管理：名称、图标、颜色、每周频率、提醒时间、备注；归档、软删除
- 日历页：月历完成度着色、按月切换、月度统计、选中日期详情
- 统计页：本月完成率、近 14 天完成趋势、连续/最长连续天数
- 提醒：系统日历事件提醒，支持重复、计划日期、达标取消、撤销后重新安排
- 设置页：备份导出/导入、提醒权限、音效、语言切换
- 国际化：中英文切换
- 庆祝：打卡小红花动画

## 项目当前开发状态

- 当前 GitHub main 分支为唯一权威开发基准。
- 提醒功能代码完成并通过自动化测试，真机通知验收进行中（HONOR 设备已验证 Phone 日历可触发通知）。
- 提醒权限边界：至千里的日历读写权限用于创建和管理提醒事件；通知权限用于应用自身的测试通知；日历应用的通知与声音由系统日历应用管理。
- 坚果云同步：仅完成调研与设计，代码未实施。
- 备份功能：已完成用户验收。
- 大型构建与测试在 GitHub Actions 云端执行。

## GitHub Actions 云端构建

- 工作流文件：`.github/workflows/android-build.yml`
- 触发：push 到 main、pull_request、workflow_dispatch
- test job：flutter analyze、flutter test、Android 单元测试
- release job：构建正式签名 Release APK，校验证书 SHA-256，上传 Artifact（保留 14 天）
- 不创建 GitHub Release。

## 如何获得测试安装包

1. 打开 GitHub 仓库 Actions 页面。
2. 选择最近一次成功的 Run。
3. 在 Artifacts 区下载 `zhiqianli-<版本>-build<构建号>-release-<run_number>`。
4. 在 Android 设备上安装 APK。

## 重要文档索引

| 文档 | 说明 |
|---|---|
| `PROJECT_STATUS.md` | 项目当前状态（唯一权威） |
| `PRODUCT_SPEC.md` | 产品需求与已确认决策 |
| `ARCHITECTURE.md` | 技术架构说明 |
| `DEVELOPMENT_GUIDE.md` | 开发规范 |
| `CLOUD_DEVELOPMENT.md` | GitHub 云端开发规范 |
| `RELEASE_AND_SIGNING.md` | 正式签名与发布规范 |
| `docs/db-schema.md` | 数据库 schema v1 原始设计稿（已被 v4 替代） |
| `docs/feature-001/FEATURE_001_DATA_MODEL.md` | 数据模型 v2 设计 |
| `docs/ZQL-NEXT-002_NUTSTORE_SYNC_DESIGN.md` | 坚果云同步设计报告（待批准） |
| `docs/PROJECT_CONVENTIONS.md` | 命名与目录规范 |
| `CHANGELOG.md` | 变更记录 |

## 运行与构建

环境要求：Flutter 3.47.0 / Dart 3.13.0，Android SDK（Java 17+）。

```bash
flutter pub get
flutter analyze
flutter test
```

大型构建与测试请在 GitHub Actions 云端执行，不在本机执行。