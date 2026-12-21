# 至千里 · DayByDay

> 不积跬步，无以至千里

面向 Android 的个人习惯打卡应用，本地优先、零运维、无需自建服务器。

- 中文产品名称：至千里
- 英文产品名称：DayByDay
- 产品理念：不积跬步，无以至千里
- 当前版本：1.0.0（骨架版）

## 产品定位

参考“小日常”功能结构的个人习惯管理工具：创建习惯、每日打卡、查看日历与统计。当前阶段以可靠的本地数据基础为核心，为未来多端同步预留数据结构与接口，不实现任何云服务、账号系统或提醒触发。

## 技术栈

| 项目 | 选择 |
|---|---|
| 开发框架 | Flutter 3.47.0（Android 优先） |
| 语言 | Dart |
| 状态管理 | Provider |
| 本地数据库 | SQLite（`sqflite`，三张表：`habits` / `check_ins` / `meta`） |
| 数据访问 | DAO + Repository（异步事务，串行写入队列） |
| 标识 | `uuid` v4（旧数据迁移时缺 id 用确定性 v5） |
| 备份格式 | JSON 信封 v2（兼容 v1 导入） |
| 未来同步 | 按记录合并（`mergeFromRemote` 仅预留接口，本阶段未启用） |

## 功能概览

- 今日页：习惯卡片、一键打卡/撤销、日期切换补卡、当日完成进度
- 习惯管理：名称、图标、颜色、每周频率、提醒时间（仅保存）、备注；归档、软删除
- 日历页：月历完成度着色、按月切换、月度统计、选中日期详情
- 统计页：本月完成率、近 14 天完成趋势、连续/最长连续天数
- 设置页：备份导出/导入、归档恢复

数据库结构与迁移设计见 [`docs/db-schema.md`](docs/db-schema.md)，项目命名与目录规范见 [`docs/PROJECT_CONVENTIONS.md`](docs/PROJECT_CONVENTIONS.md)，当前进度见 [`PROJECT_STATUS.md`](PROJECT_STATUS.md)，变更记录见 [`CHANGELOG.md`](CHANGELOG.md)。

## 运行与构建

环境要求：Flutter 3.47.0 / Dart 3.13.0，Android SDK（Java 17+）。

```bash
flutter pub get

# 可选：检查与测试
flutter analyze
flutter test

# 构建调试 APK（产物：build/app/outputs/flutter-apk/app-debug.apk）
flutter build apk --debug

# 安装到已连接的 Android 设备
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

> 依赖与 Gradle 插件首次构建需要访问 pub.dev / Maven 仓库；本机已缓存常用依赖。若在离线环境，先执行 `flutter pub get --offline`。

## 目录结构

```
DayByDay/
├── android/                     # Android 原生工程
├── docs/
│   ├── db-schema.md             # SQLite schema 与迁移设计
│   ├── PROJECT_CONVENTIONS.md   # 项目命名与目录管理规范
│   └── DBD-OPS-001_MIGRATION_REPORT.md
├── lib/
│   ├── main.dart
│   ├── db/                      # 数据库、DAO、备份编解码、迁移
│   ├── models/                  # 数据模型
│   ├── pages/                   # 页面 UI
│   ├── state/                   # 状态与仓储
│   ├── storage/                 # 旧版数据只读访问
│   └── utils/                   # 日期工具
├── test/                        # 单元测试（6 个）
├── pubspec.yaml
├── README.md
├── CHANGELOG.md
└── PROJECT_STATUS.md
```

## 当前未实现

本地提醒通知触发、WebDAV/云同步、账号系统、桌面小组件、积分/成就、主题装扮、日记、iOS 适配、真实上架签名与隐私合规。
