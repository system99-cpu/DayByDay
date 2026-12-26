# DBD-UX-FIX-001 阶段 A 调查报告

## 1. 基本信息

- 项目：至千里 / DayByDay
- 任务：DBD-UX-FIX-001
- 阶段：A（仅调查，未修改代码）
- 基线：Git HEAD `37d2ec0420d770334d341000a69b03c4020fd393`，分支 `main`
- 报告日期：2026-12-22

## 2. 问题一：习惯闹钟不响

### 2.1 已确认事实

- 习惯编辑页保存 `reminder` 字段，格式为 `HH:mm` 或空字符串。
- `Habit.reminder` 保存到 SQLite `habits.reminder`。
- `reminder` 会进入备份与迁移。
- `PROJECT_STATUS.md` 明确写明：阶段 6 “本地提醒通知”状态为“未开始（当前仅保存 reminder 字段）”。
- `docs/db-schema.md` 明确写明：`reminder` 为 `HH:mm`，**仅保存，不触发通知**。
- `AndroidManifest.xml` 没有通知、精确闹钟、后台运行或开机启动相关权限。
- `lib/services` 只有 `sound_service.dart`，没有提醒、通知或定时任务服务。
- 没有 `flutter_local_notifications`、`android_alarm_manager`、`workmanager` 等依赖的使用证据。

### 2.2 根因判断

**闹钟功能尚未实现。**  
“不响”不是定时任务注册失败或通知显示失败，而是系统根本没有注册任何定时任务或通知。

当前 `reminder` 只是习惯元数据，用于 UI 显示（例如卡片副标题“提醒 07:00”）。

### 2.3 故障环节区分

- 时间未保存：未确认为当前故障；保存逻辑存在。
- 定时任务未注册：是当前实际状态，因为根本没有实现注册。
- 已注册但未触发：不适用。
- 已触发但通知未显示：不适用。
- 通知显示但无声音：不适用。

### 2.4 平台与范围说明

如果阶段 B 要实现提醒，可能需要：
- 新增通知插件依赖。
- Android 通知权限。
- 可能需要精确闹钟权限或系统闹钟能力。
- 应用重启/设备重启后的重新注册逻辑。
- 后台限制与省电策略处理。

这超出了 FEATURE-001 已冻结范围。M3 明确不包含通知触发功能。因此该问题应作为新增或扩展范围处理，不能仅视为 M3 音效问题的修补。

### 2.5 相关文件

- `lib/pages/habit_edit_page.dart`：提醒时间选择与保存。
- `lib/models/habit.dart`：`reminder` 字段。
- `lib/db/habit_dao.dart`：保存/读取 `reminder`。
- `lib/db/app_database.dart`：`reminder TEXT NOT NULL DEFAULT ''`。
- `lib/pages/home_page.dart`：显示 `提醒 ${habit.reminder}`。
- `AndroidManifest.xml`：无通知/闹钟权限。
- `PROJECT_STATUS.md`、`docs/db-schema.md`：明确说明仅保存。

### 2.6 未验证事项

- 未在设备上验证任何提醒行为，因为功能未实现。
- 未验证通知权限、精确闹钟权限或后台限制。

## 3. 问题二：打卡成功音效不响

### 3.1 已确认事实

- `pubspec.yaml` 声明 `audioplayers: ^6.8.1`。
- `pubspec.yaml` 声明资源 `assets/sounds/check_in.wav`。
- 资源文件存在：`assets/sounds/check_in.wav`（15,920 bytes）。
- `SoundPlayer` 抽象定义在 `lib/services/sound_service.dart`。
- 生产实现 `AudioplayersSoundPlayer`：
  - 延迟创建 `AudioPlayer`。
  - 调用 `player.stop()` 后 `player.play(AssetSource('sounds/check_in.wav'))`。
  - 捕获并吞掉所有异常。
- `HomePage` 在 `initState` 中创建生产播放器（除非测试注入）。
- `_handlePendingTap` 在 `repo.checkIn` 成功且 `!result.alreadyChecked` 后：
  - 仅当 `repo.soundEnabled` 为 true 时调用 `unawaited(_soundPlayer.playSuccess())`。
  - 然后显示日志弹层或 Snackbar。
- `HabitRepository.soundEnabled` 默认 `false`。
- `getSoundEnabled()` 从 meta 读取；缺失或非 `'1'` 均为关闭。
- `setSoundEnabled` 写 meta 并更新缓存。
- 设置页有开关：`打卡成功音效`，副标题说明开启后播放短提示音。

### 3.2 代码路径

1. 用户打卡。
2. `repo.checkIn` 成功并返回非 alreadyChecked。
3. 若 `soundEnabled == true`，调用 `_soundPlayer.playSuccess()`。
4. 播放器创建/复用、stop、play 资源。
5. 异常被吞掉，UI 继续。

### 3.3 可能原因

按优先级：

1. **开关默认关闭。** 用户可能未开启音效。这是设计行为，不是缺陷。
2. **系统媒体音量、静音或勿扰模式。** 应用遵循系统设置，不会绕过。
3. **播放调用异常被吞掉。** `catch (_) {}` 隐藏了加载或播放失败原因。
4. **页面/弹层生命周期。** 播放使用 `unawaited`，如果播放器或页面状态异常，可能无法完成，但代码本身不会等待。
5. **真机音频资源或 audioplayers 平台行为。** 单元测试使用替身，不能证明真实音频播放。

### 3.4 必须区分的情况

- 播放调用没有执行：可能因为 `soundEnabled == false` 或 alreadyChecked。
- 播放调用执行但加载失败：可能资源路径或平台问题，但异常被吞掉。
- 加载成功但播放失败：可能系统音量/静音/勿扰或播放器状态。
- 已播放但用户听不到：系统音量/静音/勿扰或设备输出。

### 3.5 诊断证据缺口

- 当前没有日志证明 `playSuccess()` 是否被调用。
- 当前没有日志证明 `AudioPlayer.play()` 是否成功。
- 单元测试只验证 Fake/TestSoundPlayer 的调用次数，不验证真实音频。
- 真机 M3 无法客观确认播放，因此 F09 仍为未验证。

### 3.6 相关文件

- `lib/services/sound_service.dart`
- `lib/pages/home_page.dart`（`_handlePendingTap`）
- `lib/state/habit_repository.dart`（`soundEnabled`、`setSoundEnabled`、`load`）
- `lib/db/habit_dao.dart`（`getSoundEnabled`、`setMeta`）
- `lib/pages/settings_page.dart`（开关 UI）
- `pubspec.yaml`（audioplayers、assets）
- `assets/sounds/check_in.wav`

### 3.7 未验证事项

- 真实设备开启开关后播放是否成功。
- 关闭开关后是否不播放。
- 重启后开关状态是否保持。
- 系统静音/勿扰时的实际表现。

## 4. 问题三：首页筛选布局改为顶部 Tab

### 4.1 当前实现

`HomePage` 目前有两套筛选状态：

1. `_filter`：分类筛选，取值为 `null`（全部）、`'uncategorized'` 或分类 ID。
2. `_tab`：状态筛选，`0` = 待完成，`1` = 已完成。

UI 结构：
- 顶部 `_Header`。
- `_categoryFilterBar`：横向滚动的 `ChoiceChip`，包含“全部”“未分类”和动态分类。
- 下方两列 `_TabButton`：待完成 / 已完成。
- 内容根据 `_tab` 显示 pending 或 done，同时受 `_filter` 影响。

当前默认 `_tab = 0`，因此默认显示待完成。但分类筛选和状态筛选分离，视觉上分成两层。

### 4.2 目标交互

建议改为单行横向滚动的顶部 Tab，Tab 顺序：
1. 今日待完成
2. 已完成
3. 全部
4. 未分类
5. 动态分类 Tab

要求：
- 默认显示“今日待完成”。
- 每个 Tab 显示数量。
- 选中 Tab 有明确视觉状态。
- Tab 数量多时横向滚动，不挤成两行。
- 分类增删后 Tab 自动更新。
- 不改变现有打卡、分类筛选、待完成/已完成数据规则。
- 选择状态不应因普通页面刷新而无故跳回。

### 4.3 建议实现方案（阶段 B 才实施）

方案 A（推荐）：保留 `_filter` 和 `_tab` 的数据语义，但把它们映射到一个扁平 Tab 索引。

- Tab 0：今日待完成 → `_tab = 0`，`_filter = null`
- Tab 1：已完成 → `_tab = 1`，`_filter = null`
- Tab 2：全部 → `_tab` 可表示全部，或新增 `_status = all`
- Tab 3：未分类 → `_filter = 'uncategorized'`
- Tab 4+：分类 → `_filter = category.id`

需要新增一个状态筛选值 `all`，或让 `_tab` 支持 0/1/2（待完成/已完成/全部）。

方案 B：使用 `TabController` + `TabBar` + `TabBarView`。  
风险：动态分类 Tab 数量变化时，Controller length 需要重建；状态恢复需要额外处理。

建议阶段 B 先采用方案 A，保持现有 `ListView` 内容渲染，只替换筛选控件和状态映射，降低风险。

### 4.4 数量显示

- 今日待完成：`pending.length`
- 已完成：`done.length`
- 全部：`scheduled.length`
- 未分类：该分类下的 scheduled 数量
- 分类：该分类下的 scheduled 数量

注意：数量应基于当前 `_selectedDay` 和已打卡状态计算，与现有 `scheduled` 逻辑一致。

### 4.5 状态生命周期

- `_selectedTabIndex` 保存在 `State` 中。
- 分类删除后，如果当前 Tab 指向已删除分类，回退到“全部”或“今日待完成”。
- 新增分类追加到 Tab 末尾，不改变当前选中。
- 普通 `setState` 不重置 `_selectedTabIndex`。
- 页面重建（例如从编辑页返回）应保留当前 Tab。

### 4.6 相关文件

- `lib/pages/home_page.dart`
  - `_tab`
  - `_filter`
  - `_categoryFilterBar`
  - `_TabButton`
  - `_buildContent`
  - `scheduled`, `pending`, `done`

### 4.7 未验证事项

- 未实现，因此未进行 UI/交互验证。
- 未确认 Material `TabBar` 与现有主题、滚动行为是否完全匹配。
- 未确认动态分类 Tab 在大量分类下的表现。

## 5. 影响范围总结

### 5.1 闹钟

- 涉及新增功能，不是现有 M3 范围。
- 可能新增依赖、权限、Android 原生配置、数据库字段或 meta。
- 需要用户批准扩展范围。

### 5.2 音效

- 不涉及数据库、备份或权限。
- 可能需要诊断日志和真机验证。
- 默认关闭是设计行为。

### 5.3 首页 Tab

- 仅 UI/状态管理改动。
- 不改变数据库、备份或打卡规则。
- 需要更新 widget tests。

## 6. 建议的阶段 B 工作

### 6.1 闹钟（需先批准范围）

- 确定是否实现通知提醒。
- 选择通知插件与注册策略。
- 设计权限申请与用户提示。
- 实现提醒保存、更新、删除同步。
- 处理重启与后台限制。
- 增加测试与真机验证。

### 6.2 音效

- 增加最小诊断日志（不吞异常或记录失败原因）。
- 在真机开启音效并验证播放。
- 验证关闭不播放、重启保持。
- 可能调整 `AudioPlayer` 生命周期或播放参数。

### 6.3 首页 Tab

- 实现扁平 Tab 状态映射。
- 替换两层筛选为单行横向滚动 Tab。
- 保持默认“今日待完成”。
- 更新 counts。
- 处理分类增删后的 Tab 索引。
- 更新/新增 widget tests。

## 7. 事实、推测与未验证

### 已确认事实

- 闹钟功能未实现，`reminder` 仅保存。
- 音效代码在 `soundEnabled == true` 时调用播放。
- 音效默认关闭。
- 音效异常被吞掉。
- 首页当前有 `_filter` 和 `_tab` 两层状态。
- 首页默认 `_tab = 0`（待完成）。

### 推测

- 用户未开启音效可能是“不响”的主要原因之一。
- 真机播放失败可能与 audioplayers 平台行为或系统音量有关。
- 扁平 Tab 可在不改变数据规则的前提下实现。

### 未验证

- 任何真实设备提醒行为。
- 真实设备音效播放。
- 新首页 Tab 的实际交互与视觉效果。

## 8. 阶段 A 停止点

本报告完成。未修改代码、数据库、配置、依赖或测试。等待用户审查并批准阶段 B。
