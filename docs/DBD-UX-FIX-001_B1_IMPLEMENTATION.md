# DBD-UX-FIX-001-B1 打卡音效默认开启实施报告

## 1. 基本信息

- 项目：至千里 / DayByDay
- 任务：DBD-UX-FIX-001-B1
- 基线：`main`，HEAD `37d2ec0420d770334d341000a69b03c4020fd393`
- 报告日期：2026-12-22
- 范围：仅打卡音效，默认开启。未涉及 B2/B3。

## 2. 修改文件

- `lib/db/habit_dao.dart`
  - `getSoundEnabled()`：缺失设置返回 `true`；仅显式 `'0'` 返回 `false`。
  - 新增 `ensureSoundEnabledDefault()`：一次性将旧默认关闭调整为开启，写入初始化标记，后续不覆盖用户设置。
- `lib/db/app_database.dart`
  - `onCreate`：写入 `sound_enabled='1'`。
  - `migrateToV2`：写入 `sound_enabled='1'`（`INSERT OR IGNORE`，已有值不覆盖）。
- `lib/state/habit_repository.dart`
  - `_soundEnabled` 初始值改为 `true`。
  - `load()` 调用 `ensureSoundEnabledDefault()` 后再读取 `soundEnabled`。
- `lib/services/sound_service.dart`
  - 播放异常改为 `catch (Object error, StackTrace stackTrace)` 并 `debugPrint` 记录。
  - 释放异常同样记录。
- `test/db_migration_v2_test.dart`
  - 默认值与迁移预期改为开启。
- `test/m3_f07_f08_f09_test.dart`
  - 默认开启相关断言与播放次数预期调整。

## 3. 数据初始化逻辑与执行时机

- 执行时机：`HabitRepository.load()`，在读取 `soundEnabled` 之前。
- 逻辑：
  1. 读取 `sound_enabled_default_initialized`。
  2. 若已为 `'1'`，直接返回，不覆盖用户设置。
  3. 若未初始化，且 `sound_enabled` 缺失或为 `'0'`，写入 `'1'`。
  4. 写入初始化标记 `'1'`。
- 新建数据库：`onCreate` 写入 `sound_enabled='1'`。
- v1 升级：`migrateToV2` 在缺失时写入 `'1'`。

## 4. 关键代码位置

- `lib/db/habit_dao.dart`：`getSoundEnabled()`、`ensureSoundEnabledDefault()`。
- `lib/db/app_database.dart`：`onCreate`、`migrateToV2` 中 `sound_enabled` 写入。
- `lib/state/habit_repository.dart`：`load()` 调用初始化；`setSoundEnabled()` 持久化。
- `lib/services/sound_service.dart`：`AudioplayersSoundPlayer.playSuccess()`、`dispose()`。
- `lib/pages/home_page.dart`：`_handlePendingTap` 中事务成功后按条件播放。

## 5. 播放规则实现

- 成功打卡、非重复、开关开启、事务提交后播放一次。
- 重复打卡、撤销、跳过、取消、归档、删除不播放。
- 播放使用 `unawaited`，不阻塞 UI；异常被捕获并记录。
- 使用默认媒体播放，不设置自定义音量，遵循系统媒体音量、静音、勿扰。

## 6. 测试结果

- `flutter analyze`：No issues found!
- `flutter test`：142/142 通过。
- 关键更新：
  - 新库默认开启。
  - 缺失设置读取为开启。
  - 显式 `'0'` 读取为关闭。
  - 初始化后用户设置 `'0'` 重启仍为关闭。
  - 打卡成功播放一次；重复/撤销/跳过/归档/删除不播放。

## 7. APK 构建

- `flutter build apk --debug`：成功。
- APK：`build/app/outputs/flutter-apk/app-debug.apk`
- 安装：`adb install -r` 成功，保留数据。

## 8. 真机验证

设备：HONOR BKQ-AN20 / Android 17 / arm64-v8a。

- APK 安装成功。
- Flutter UI 通过系统无障碍树不可直接读取，无法自动确认设置页开关状态。
- 听测结果：未在本轮自动执行，需人工听测。以下项目标记为未验证：
  1. 成功打卡是否实际听到一次提示音。
  2. 重复打卡是否不重复播放。
  3. 关闭音效后打卡是否不播放。
  4. 关闭/开启后重启状态是否保持。
  5. 系统静音/勿扰下的实际表现。

## 9. 风险与限制

- 已升级到 v2 且 meta 为 `'0'` 的现有库会通过初始化逻辑统一转为开启一次；之后用户可关闭。
- 真实音频播放和系统音量/静音/勿扰行为需要人工听测确认。
- 单元测试使用替身，不能证明真实音频播放。

## 10. 停止点

B1 实施完成并停止，等待用户审查。未启动 B2/B3，未提交 Git，未 push。