# DBD-OPS-001 迁移报告

- 任务编号：DBD-OPS-001
- 项目：至千里 / DayByDay
- 执行日期：2026-12-21
- 性质：工程管理与目录迁移，不包含任何功能变更

## 1. 迁移前路径与状态

| 项目 | 值 |
|---|---|
| 原始项目路径 | `/Users/funny/MonkeyCode` |
| 原始 Git 状态 | 原目录**不是 Git 仓库**（无 `.git`、无提交历史），任务书中“保留完整历史”不适用 |
| 原目录大小 | 约 2.2 GB（其中 `build/` 2.1 GB，`.dart_tool/` 151 MB） |
| Flutter / Dart | Flutter 3.47.0（stable）/ Dart 3.13.0 |
| Android applicationId | `com.funny.habit.daily_habit` |
| Android namespace | `com.funny.habit.daily_habit` |
| Android 显示名（迁移前） | 每日小习惯 |
| Dart 包名 | `daily_habit` |
| 旧 APK | `/Users/funny/MonkeyCode/build/app/outputs/flutter-apk/app-debug.apk`（约 184 MiB） |
| 绝对路径引用 | 源码与 Git 跟踪文件无绝对路径；仅 `android/local.properties`（SDK 路径）、`.dart_tool/`（缓存）、`.idea/`（IDE 配置）含本机路径，均已排除不迁移 |

## 2. 迁移基线快照

迁移前在 `Developer/Archives/` 建立：

- `DayByDay_baseline_20261221.tar.gz`（97 KB）：源码、文档、测试、Android 工程配置（排除 build、.dart_tool、.idea、.gradle 缓存）
- `DayByDay_baseline_20261221_debug.apk`（184 MB）：迁移前调试 APK

基线验证：`flutter analyze` 无问题；`flutter test` 6 个测试通过。

## 3. 路径变化

| 项目 | 路径 |
|---|---|
| 迁移前 | `/Users/funny/MonkeyCode` |
| 新项目路径 | `/Users/funny/Developer/Projects/DayByDay` |
| 旧目录归档路径 | `/Users/funny/MonkeyCode_Archive_20261221` |
| 基线快照 | `/Users/funny/Developer/Archives/DayByDay_baseline_20261221.tar.gz` |

同时建立统一工作区：`Developer/Projects/`、`Developer/Tools/`、`Developer/Archives/`（原有 `Developer/android-tools/` 未改动，未创建空的 `FutureProjects`）。

## 4. 迁移过程

1. 检查旧目录：无 Git 仓库、记录 applicationId / 显示名 / Flutter 版本 / APK / 绝对路径引用。
2. 创建 `Developer/Projects`、`Tools`、`Archives` 目录，生成基线快照与基线 APK 副本。
3. 使用 `rsync` 复制源码至 `Developer/Projects/DayByDay`，排除 `build/`、`.dart_tool/`、`.idea/`、`android/.gradle/`、`android/.kotlin/`、`.flutter-plugins-dependencies`、`*.iml`、`android/local.properties`，保留 `android/` 原生工程与 `.gitignore`。
4. 在新目录 `git init -b main`，提交基线 `f820cf5`（全部源码、测试、`docs/db-schema.md`、`pubspec.*`）。
5. 在新目录离线校验依赖、静态分析、测试与 APK 构建，全部通过。
6. 进行身份规范化：README / CHANGELOG / PROJECT_STATUS / `docs/PROJECT_CONVENTIONS.md`；Android 显示名改为「至千里」（仅修改 `AndroidManifest.xml` 的 `android:label`，applicationId 与 namespace 未动）。
7. 再次 `flutter analyze`、`flutter test`、`flutter build apk --debug`；用 `aapt dump badging` 核对包名与桌面标签。
8. 旧目录添加 `.ARCHIVED_20261221` 标记后重命名为 `MonkeyCode_Archive_20261221`，未删除任何文件。

## 5. 文件变更清单（相对迁移前）

| 文件 | 操作 | 说明 |
|---|---|---|
| `lib/**`、`test/**` | 原样迁移 | 逐文件比对与旧目录一致（`app_database.dart`、`habit_dao.dart`、`migrator.dart`、`backup_codec.dart`、`habit_repository.dart`、`habit.dart`、`legacy_prefs.dart`、`main.dart`） |
| `pubspec.yaml`、`pubspec.lock` | 原样迁移 | 未增删依赖、未升级版本 |
| `docs/db-schema.md` | 原样迁移 | 数据库 schema 未变 |
| `android/` | 迁移并修改 1 处 | `android/app/src/main/AndroidManifest.xml`：`android:label` 由「每日小习惯」改为「至千里」 |
| `README.md` | 重写 | 至千里 / DayByDay 产品介绍、技术栈、运行构建方法 |
| `CHANGELOG.md` | 新增 | 记录当前阶段工作 |
| `PROJECT_STATUS.md` | 新增 | 进度、Git 基线、schema 版本、测试状态、待办 |
| `docs/PROJECT_CONVENTIONS.md` | 新增 | 统一命名与目录管理规范 |
| `docs/DBD-OPS-001_MIGRATION_REPORT.md` | 新增 | 本报告 |
| `.idea/`、`build/`、`.dart_tool/`、`android/.gradle/`、`local.properties` | 不迁移 | IDE 临时文件与本机构建缓存，由新环境 `flutter pub get` / 构建重新生成 |
| `.ARCHIVED_20261221` | 新增（旧目录） | 归档标记 |

## 6. Git 基线

- 分支：`main`
- `f820cf5` `feat: 初始化至千里（DayByDay）项目基线（SQLite 数据层与核心打卡功能）`
- `a81c349` `docs: 建立至千里项目文档与命名规范，更新 Android 显示名称`
- 说明：原 `MonkeyCode` 目录不是 Git 仓库，因此新仓库为迁移后的首个基线，不存在可保留的旧提交历史；未重写任何历史。

## 7. 验证结果

在新目录 `/Users/funny/Developer/Projects/DayByDay`：

| 检查 | 结果 |
|---|---|
| `flutter pub get --offline` | 通过（依赖版本未变） |
| `flutter analyze` | No issues found |
| `flutter test` | 6 个测试全部通过 |
| `flutter build apk --debug` | 成功，`build/app/outputs/flutter-apk/app-debug.apk`，约 154 MB（约 154 MiB） |
| `aapt dump badging` | `package: name='com.funny.habit.daily_habit'`，`application-label:'至千里'` |
| 代码一致性 | 8 个核心源码/配置与旧目录逐字节相同 |
| schema 一致性 | `AppDatabase.version = 1`，三张表与索引未变；迁移、备份、仓储代码未变 |

## 8. 归档位置与后续注意

- 旧目录：`/Users/funny/MonkeyCode_Archive_20261221`（保留全部原始文件，含旧 APK 与构建缓存，不再开发；归档标记 `.ARCHIVED_20261221` 位于该目录内）
- 基线快照与基线 APK：`/Users/funny/Developer/Archives/DayByDay_baseline_20261221.*`
- 未迁移 `android/local.properties`，新目录已由 Flutter 重新生成指向本机 SDK 的配置
- `pubspec.yaml` 的 Dart 包名仍为 `daily_habit`，Android `applicationId` 仍为 `com.funny.habit.daily_habit`；按要求未修改，如需重命名须另行评估（改动包名需同步 `import 'package:daily_habit/...'` 与原生 `MainActivity` 包路径）
