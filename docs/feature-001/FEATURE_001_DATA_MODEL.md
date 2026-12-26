# FEATURE_001_DATA_MODEL · 数据库设计与迁移

> 基线：DayByDay `37d2ec0`，SQLite schema `version = 1`，表：`habits` / `check_ins` / `meta`。  
> 本文定义第一阶段目标：**数据库 schema 升级到 v2**（新增 1 张表 + 既有表加列），**备份格式升级到 v3**（见 `FEATURE_001_BACKUP_V3.md`）。两者版本号不同，注意区分。  
> 竞品参考：Android 应用「小习惯」Small Daily 7.1.4（`com.android.yzd.habit`），只借鉴字段能力，不复制其实现与素材。

## 1. 设计约束（必须保持）

- 保留现有列与语义：`id`（UUID）、`created_at`、`updated_at`、`rev`、`dirty`、`deleted_at`（软删除 tombstone）、`archived`、`weekdays`（非空 1..7 字符串）。
- 保留 `check_ins` 的 `UNIQUE (habit_id, date)`：第一阶段每个习惯每天最多一条打卡记录。
- 不建 SQLite 外键约束（沿用现有“逻辑外键 + 应用层/备份层校验”策略，避免同步乱序与删除顺序问题）。
- 不物理删除业务数据（除备份整库恢复时的覆盖）；习惯与分类使用软删除 tombstone。
- 所有写操作在单事务内完成，并维护 `rev+1`、`dirty=1`、`updated_at=now`。
- 不用新表存日志/详情/鼓励语：它们的基数都是“每习惯 1 条”或“每打卡 1 条”，直接放列最省事，也天然进入备份。

## 2. 目标 Schema v2

### 2.1 `habits`（既有表，新增 10 列）

| 列 | 类型 | 约束/默认值 | 说明 |
|---|---|---|---|
| `category_id` | TEXT | NULL | 逻辑外键 → `categories.id`；NULL 表示“未分类” |
| `schedule_type` | TEXT | NOT NULL DEFAULT `'weekdays'` | `'weekdays'` 或 `'interval'`；应用层与备份层校验取值，不依赖 SQLite CHECK |
| `interval_days` | INTEGER | NULL | 仅 interval 必填；2–365 |
| `start_date` | TEXT | NULL | 仅 interval 必填；`yyyy-MM-dd` |
| `end_date` | TEXT | NULL | 仅 interval 可选；`yyyy-MM-dd`，非空时 ≥ `start_date` |
| `precheck_enabled` | INTEGER | NOT NULL DEFAULT 0 | 1=打卡前显示详情 |
| `precheck_content` | TEXT | NOT NULL DEFAULT `''` | 纯文本，≤500 字（按 Dart 字符串长度计算；UI `maxLength: 500`） |
| `post_note_enabled` | INTEGER | NOT NULL DEFAULT 0 | 1=打卡成功后弹日志输入 |
| `encouragement_enabled` | INTEGER | NOT NULL DEFAULT 0 | 1=显示鼓励语 |
| `encouragement_text` | TEXT | NOT NULL DEFAULT `''` | 固定文本，≤60 字 |

**字段不变量**（保存、迁移后读取、备份校验；模型 `validate()` 统一实现）：

- `schedule_type == 'weekdays'` ⇒ `interval_days IS NULL AND start_date IS NULL AND end_date IS NULL`。
- `schedule_type == 'interval'` ⇒ `interval_days ∈ [2,365]`，`start_date` 非空合法，`end_date` 为空或合法且 `end_date ≥ start_date`。
- `weekdays` 任何模式都必须是非空 1..7 列表（interval 模式为占位，不参与计算）。
- `precheck_enabled == 1` ⇒ `precheck_content.trim().isNotEmpty`（保存与备份校验；数据库迁移/旧数据读取时若为空则按空内容容错显示，不阻止读取）。
- `encouragement_enabled == 1` ⇒ `encouragement_text.trim().isNotEmpty`（同上）。
- 文本超长：保存时阻止；读取旧数据/备份时超过限制视为非法备份（备份）或截断展示（本地数据库异常数据，容错处理，不崩溃）。
- `category_id` 若指向不存在或已删除（`deleted_at IS NOT NULL`）的分类：**读取时视为未分类**（防御）；保存时强制置 NULL；备份导入时直接拒绝（见备份文档）。

### 2.2 `categories`（新建表）

| 列 | 类型 | 约束/默认值 | 说明 |
|---|---|---|---|
| `id` | TEXT | PRIMARY KEY | UUID v4 |
| `name` | TEXT | NOT NULL | 去首尾空格后 1–20 字 |
| `sort_order` | INTEGER | NOT NULL | 升序排列；0,1,2… |
| `created_at` | INTEGER | NOT NULL | 毫秒时间戳 |
| `updated_at` | INTEGER | NOT NULL | 毫秒时间戳 |
| `rev` | INTEGER | NOT NULL DEFAULT 1 | 修订号（每次写 +1） |
| `dirty` | INTEGER | NOT NULL DEFAULT 1 | 未同步标记（沿用现状，本阶段不实现同步） |
| `deleted_at` | INTEGER | NULL | 软删除时间；NULL 表示有效 |

索引：

```sql
CREATE INDEX idx_categories_deleted_at ON categories (deleted_at);
CREATE UNIQUE INDEX idx_categories_active_name ON categories (name COLLATE NOCASE) WHERE deleted_at IS NULL;
```

- 名称唯一：应用层先 `trim()` 再按英文大小写不敏感比较与插入（如 `Study` 与 `study` 视为重名）；部分唯一索引（`COLLATE NOCASE`）作为数据库兜底。
- 软删除后的分类名称可再次使用（索引只覆盖 `deleted_at IS NULL`）。
- 排序：`sort_order` 允许重复（异常情况下用 `sort_order ASC, created_at ASC, id ASC` 稳定排序）；拖动排序后批量写为 0..n-1，同一事务，每行 `rev+1, dirty=1, updated_at=now`。

### 2.3 `check_ins`（既有表，新增 2 列）

| 列 | 类型 | 约束/默认值 | 说明 |
|---|---|---|---|
| `note` | TEXT | NOT NULL DEFAULT `''` | 打卡后日志，纯文本 ≤500 字 |
| `completed_at` | INTEGER | NOT NULL DEFAULT 0 | 最近一次有效打卡时间（毫秒时间戳）；首次打卡 = `created_at`；迁移旧行回填为 `created_at` |

- 保留 `UNIQUE (habit_id, date)`、`id`、时间戳、`rev`、`dirty`、`deleted_at`。
- `note` 属于这条打卡记录（含 tombstone）。撤销打卡只置 `deleted_at`，**不清空 `note`**；再次打卡复用同一行（`id` 不变）并保留 `note`。
- 三个时间字段分工：`created_at` = 记录首次创建时间；`completed_at` = 最近一次有效打卡时间；`updated_at` = 最近一次数据修改时间（含编辑日志）。
- 显示完成时间（已完成卡片、完成详情、历史记录）一律取 `completed_at`，不使用 `created_at`。

### 2.4 `meta`

新增键：

| key | value | 说明 |
|---|---|---|
| `schema_version` | `'2'` | 与 `PRAGMA user_version` 保持一致（现有冗余键，迁移时更新；v1 库此前未写该键也在此补写） |
| `sound_enabled` | `'1'` / `'0'` | 全局打卡音效开关，**默认 `'0'`（关闭）**；新安装与升级均默认关闭，由用户在设置页主动开启；键缺失按关闭处理。设备级设置，**不写入备份**；恢复备份不改变本机开关 |

保留 `device_id`、`migrated_from_prefs` 不变。

### 2.5 打卡、备注、撤销的精确语义（任务 3 对应）

| 操作 | 数据库行为 | 备注/日志行为 | UI 表现 |
|---|---|---|---|
| 首次打卡 | 无同日记录：插入新行，`note=''`，`created_at=now`，`completed_at=now`，`rev=1,dirty=1` | 无备注 | 若开启日志，弹层空输入框；完成时间即本次时间 |
| 已有效打卡时再次请求打卡 | 不变（幂等）；不新增行、不改 `rev` | 不变 | 不弹日志；提示“今日已打卡” |
| 撤销打卡 | 有效记录置 `deleted_at=now`、`rev+1`、`dirty=1`、`updated_at=now`；行、`created_at`、`completed_at` 与 `note` 均保留 | `note` **保留**在 tombstone 行 | 回待完成；再次打卡时预填原备注 |
| 撤销后再次打卡 | 复用同一行：`deleted_at=NULL`、`completed_at=now`（更新为最近一次有效打卡时间）、`rev+1`、`dirty=1`、`updated_at=now`；`id` 不变；**`created_at` 不变**（保留首次创建时间）；`note` 保留 | 保留；弹层预填旧备注，用户可改/清空/跳过 | 移入已完成；卡片/详情显示新的 `completed_at` |
| 保存日志 | `note=输入值`（允许空串清空）、`rev+1`、`dirty=1`、`updated_at=now`；**不改 `completed_at`** | 覆盖写入 | 弹层/详情关闭并更新 |
| 跳过日志 | 不改行 | 保持原值（首次为空；再次打卡保留旧值） | 关闭弹层 |
| 编辑历史日志 | 同上（不改 `completed_at`）；不要求 `post_note_enabled=1` | 覆盖写入 | 完成详情/历史记录均可进入 |
| 未启用 `post_note_enabled` | 不弹日志，但 `check_ins.note` 仍可手动查看/编辑 | 已有日志保留 | 完成详情显示日志 + “编辑日志” |

**为什么撤销后保留备注：** 撤销通常是误触或临时反悔，立即清空会造成不可恢复的数据丢失；保留在 tombstone 上也符合现有备份包含 tombstone 的全量语义。再次打卡预填旧文本让用户明确看到并决定是否保留，不静默丢数据。若用户希望清空，在弹层中清空后保存即可。

**时间字段说明（已锁定）：** 现有 `toggleCheckIn` 复活 tombstone 时不改 `created_at`，本设计保留该行为，并新增 `completed_at` 记录“最近一次有效打卡时间”：首次打卡时 `completed_at = created_at = now`；撤销时两个时间都保留、不清空；再次打卡只把 `completed_at` 更新为 now，`created_at` 不变；编辑日志只改 `note/updated_at`，不改 `completed_at`。显示完成时间一律使用 `completed_at`。

### 2.6 分类删除、归档、删除、恢复的数据规则（任务 5 对应）

| 操作 | 数据行为 | 历史打卡 | 恢复方式 |
|---|---|---|---|
| 删除分类 | 单事务：① `UPDATE habits SET category_id=NULL, rev=rev+1, dirty=1, updated_at=? WHERE category_id=?`（不区分是否归档/软删除，保证无任何悬空引用）；② `UPDATE categories SET deleted_at=?, rev=rev+1, dirty=1, updated_at=? WHERE id=?` | 不受影响 | 不可在界面恢复（软删除保留在库与备份中）；同名分类可重建 |
| 归档习惯 | `habits.archived=1, rev+1, dirty=1, updated_at=now`；`category_id` 保留 | 全部保留，不修改 | 设置 → 已归档习惯 → 恢复（`archived=0`） |
| 恢复归档 | `archived=0`，其余不变 | 保留 | — |
| 删除习惯（二次确认后） | 软删除 `habits.deleted_at=now, rev+1, dirty=1, updated_at=now`；**不修改、不删除 `check_ins`** | 保留在 DB 与备份中；界面、今日、日历、统计均不显示（`activeHabits` 与历史页过滤 `deleted` 习惯） | 界面不可恢复；旧备份/现有 tombstone 语义保留 |
| 恢复备份（整库覆盖） | 清空 `check_ins`、`habits`、`categories` 后在同一事务导入；`dirty` 全置 1 | 备份中的全部记录（含 tombstone）恢复 | — |

**删除习惯对历史记录影响的明确口径：** 删除后，界面上无法再看到该习惯及其打卡记录与日志；但物理行仍在本地 SQLite 中，备份导出仍会包含；未来若做同步也保留 tombstone。删除确认文案必须向用户说明“界面不可恢复、历史数据仍保留在本机备份中”。

**历史记录范围（锁定）：** 历史记录页（P7）= 所有未软删除习惯（**含已归档习惯**）的有效打卡（`check_ins.deleted_at IS NULL`）；今日、日历、统计 = 未归档且未删除习惯（`activeHabits`）；已删除习惯不在界面显示历史，但数据保留在数据库与备份中。

### 2.7 归档与统计的关系

- 现有 `activeHabits` 排除 `archived` 与 `deleted`；今日、月历、统计、连续天数均基于 `activeHabits`。
- 归档习惯的有效打卡在历史记录页（P7）仍然可见并标注“已归档”；历史记录不受 `activeHabits` 过滤。
- 归档保留历史打卡：恢复后原打卡重新参与统计与连续天数（按恢复时的周期规则计算）。
- 第一阶段的归档不改变任何打卡；是否将归档习惯计入历史月完成率属于现有口径，保持现状不改。

## 3. 数据库迁移（v1 → v2）

### 3.1 版本与开关

- `AppDatabase.version`：`1` → `2`。
- `openAt` 的 `onCreate` 直接创建 v2 全量结构（`_createStatements` 更新为 v2）；并在建表后写入 `meta.schema_version='2'`，以及 `INSERT OR IGNORE INTO meta (key, value) VALUES ('sound_enabled', '0')`（新库与升级库都显式写入默认 `'0'`）。
- `onUpgrade(db, oldVersion, newVersion)`：若 `oldVersion < 2` 执行 v2 迁移步骤。sqflite 的 `onUpgrade` 运行在事务内；为明确起见，迁移函数内不再嵌套事务，失败向上抛出由 sqflite 回滚。
- 迁移完成后写入 `meta.schema_version='2'`；`PRAGMA user_version` 由 sqflite 自动置 2。

### 3.2 迁移 SQL（步骤顺序固定）

```sql
-- 1. 分类表
CREATE TABLE IF NOT EXISTS categories (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  sort_order INTEGER NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  rev INTEGER NOT NULL DEFAULT 1,
  dirty INTEGER NOT NULL DEFAULT 1,
  deleted_at INTEGER
);
CREATE INDEX IF NOT EXISTS idx_categories_deleted_at ON categories (deleted_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_categories_active_name
  ON categories (name COLLATE NOCASE) WHERE deleted_at IS NULL;

-- 2. habits 新增列（每条单独执行）
ALTER TABLE habits ADD COLUMN category_id TEXT;
ALTER TABLE habits ADD COLUMN schedule_type TEXT NOT NULL DEFAULT 'weekdays';
ALTER TABLE habits ADD COLUMN interval_days INTEGER;
ALTER TABLE habits ADD COLUMN start_date TEXT;
ALTER TABLE habits ADD COLUMN end_date TEXT;
ALTER TABLE habits ADD COLUMN precheck_enabled INTEGER NOT NULL DEFAULT 0;
ALTER TABLE habits ADD COLUMN precheck_content TEXT NOT NULL DEFAULT '';
ALTER TABLE habits ADD COLUMN post_note_enabled INTEGER NOT NULL DEFAULT 0;
ALTER TABLE habits ADD COLUMN encouragement_enabled INTEGER NOT NULL DEFAULT 0;
ALTER TABLE habits ADD COLUMN encouragement_text TEXT NOT NULL DEFAULT '';

-- 3. check_ins 新增列
ALTER TABLE check_ins ADD COLUMN note TEXT NOT NULL DEFAULT '';
ALTER TABLE check_ins ADD COLUMN completed_at INTEGER NOT NULL DEFAULT 0;
UPDATE check_ins SET completed_at = created_at WHERE completed_at = 0;

-- 4. 元数据
INSERT OR IGNORE INTO meta (key, value) VALUES ('sound_enabled', '0');
INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', '2');
```

- `sound_enabled` 使用 `INSERT OR IGNORE`：v1 库本无该键，迁移后显式写入 `'0'`（与 D-13 默认值一致）；若键已存在则不覆盖。读取侧仍保留“键缺失按关闭处理”的防御逻辑。

- 迁移不 UPDATE 任何现有 `habits` 行；`check_ins` 只执行一次 `completed_at = created_at` 回填（不修改 `rev`、`dirty`、`updated_at`）；其余新列通过默认值获得；旧行 `updated_at`、`rev`、`dirty` 不被无意义改动。
- 不创建默认分类；旧习惯 `category_id` 为 NULL → 未分类。
- 迁移不触碰 `weekdays`、`reminder`、`note`、`archived`、`deleted_at`、`created_at` 等旧列。
- 不修改 `meta.migrated_from_prefs` 与 `device_id`（`sound_enabled` 只在缺失时写入 `'0'`，已有值不覆盖）；`Migrator`（SharedPreferences v1 → SQLite）逻辑不变，仍在其事务内插入旧列，新列由默认值填充。顺序：`openDatabase(onUpgrade)` 先完成 schema v2，再在 `HabitRepository.load()` 里运行 `Migrator.run`。

### 3.3 迁移失败与回滚

- `onUpgrade` 内任一语句失败（磁盘满、数据库损坏、并发异常）：sqflite 回滚整个升级事务；`PRAGMA user_version` 保持 1；已存在的旧表/旧数据保持 v1 原样。
- `AppDatabase.openDefault()` 调用方（`main.dart`）捕获异常：不进入 `MainShell`，显示启动错误页：
  - 标题：“数据升级失败”；
  - 说明：“原数据未改动。请确认存储空间后重试；如反复失败，请勿卸载应用。”
  - 按钮：“重试” → 重新执行 `openDefault()` + `repo.load()`。
  - 可选：提供日志文本复制（错误详情），便于反馈。
- 不自动删除数据库、不自动重建空库。
- 已处于 v2 的库重复打开不触发迁移（sqflite 按 `user_version` 判断）。

### 3.4 迁移测试方式

- 使用 `sqflite_common_ffi` 临时文件库：先用原生 SQL 建 v1 三表并写入习惯/打卡/元数据，关闭；再用 `AppDatabase.openAt` 打开并断言 `user_version=2`、新列默认值、旧数据完整、索引存在、`meta.schema_version='2'`。
- 失败回滚（确定触发条件，见测试计划 D-11）：在 v1 库中预置一张缺少必要列的同名表 `categories`（例如仅 `id TEXT PRIMARY KEY`），使 `CREATE TABLE IF NOT EXISTS categories` 跳过、随后 `CREATE INDEX ... ON categories (deleted_at)` 必然失败；断言打开抛异常后库仍为 v1、旧数据与预置对象保持原样、无新增半成品列。不要使用“预置视图”作为唯一夹具（`CREATE TABLE IF NOT EXISTS` 遇视图时行为依 SQLite 版本而异，且“能否失败”不够确定）。
- `Migrator` 既有测试全部保留；新增“schema v2 下的旧 SharedPreferences 迁移”用例。

## 4. 模型与仓储层变更

### 4.1 `Habit` 模型（`lib/models/habit.dart`）

新增字段（全部带默认值，保持旧构造调用可编译）：

```dart
final String? categoryId;
final String scheduleType;      // 'weekdays' | 'interval'
final int? intervalDays;
final String? startDate;        // 'yyyy-MM-dd' 或 null
final String? endDate;          // 'yyyy-MM-dd' 或 null
final bool precheckEnabled;
final String precheckContent;
final bool postNoteEnabled;
final bool encouragementEnabled;
final String encouragementText;
```

- `toJson()` / `fromJson()` / `copyWith()` 扩展；`copyWith` 需支持把可空字段显式清空（如切换回 weekdays 时清空 `intervalDays/startDate/endDate`、清除 `categoryId`）——用哨兵或专用方法，避免 `null` 被当作“不修改”。
- `isScheduledOn` 按 `FEATURE_001_SCHEDULE.md` 实现；未知 `scheduleType` 安全按 weekdays 处理（但校验层拒绝写入/导入）。
- 新增 `String? validateForSave()` 或在 Repository 中集中校验，返回中文错误。
- `scheduleLabel` 支持 interval。
- `Habit.toDbMap/fromDbRow`（当前在 DAO 内）包含新列。
- 图标常量：`kHabitIconGroups`（6 类 × 8 个）与扁平 `kHabitIcons`（48 个唯一图标，保持旧 16 个全部在内）；`kHabitIcons` 顺序变化不影响存储（存码点）。

### 4.2 `CheckIn` 模型

- 新增 `final String note;`（默认 `''`）与 `final int completedAtMs;`（默认 0，读取时 0 回退为 `createdAtMs`）；`toJson/fromJson/copyWith` 同步；JSON 键 `completedAtMs`；`_checkInFromRow` / `_checkInToRow` 加 `note`、`completed_at` 列。
- 新增 `copyWith` 参数或专用方法处理 `note`、tombstone 恢复。

### 4.3 `Category` 新模型

```dart
class Category {
  final String id;
  final String name;
  final int sortOrder;
  final int createdAtMs;
  final int updatedAtMs;
  final int rev;
  final bool dirty;
  final int? deletedAtMs;
  // toJson / fromJson / copyWith / deleted getter
}
```

JSON 键（备份 v3 用）：`id, name, sortOrder, createdAtMs, updatedAtMs, rev, dirty, deletedAt`。

### 4.4 DAO（`lib/db/habit_dao.dart`）

| 方法 | 类型 | 行为 |
|---|---|---|
| `loadHabits()` / `findHabit()` | 改 | 读取/写入新列；`_habitFromRow` 解析新字段并做防御（非法 `schedule_type` 回退 weekdays；空 `weekdays` 沿用现有回退每天） |
| `loadCheckIns()` / `findCheckIn()` | 改 | 读取 `note` |
| `insertHabit` / `updateHabit` / `setArchived` / `softDeleteHabit` | 改 | 行映射加新列；其余语义不变 |
| `checkIn(String habitId, String date)` | 新增 | 事务内：无行→插入（`note=''`、`created_at=now`、`completed_at=now`）；有行且有效→返回 `alreadyChecked=true`，不改数据；有行且 tombstone→`deleted_at=NULL, completed_at=now, rev+1, dirty=1, updated_at=now`，保留 `note`/`created_at`。返回 `CheckInResult(checkIn, alreadyChecked, revived)`，复活记录的 `note` 供日志弹层预填 |
| `updateCheckInNote(String id, String note)` | 新增 | 事务内校验长度≤500；更新 `note`、`rev+1`、`dirty=1`、`updated_at=now`；**不改 `completed_at`**；返回更新后记录 |
| `toggleCheckIn` / `undoCheckIn` | 保留 | 兼容现有测试与代码；`undoCheckIn` 语义不变（只置 tombstone，不清 note；`created_at`/`completed_at` 均保留）。UI 新流程改用 `checkIn` / `undoCheckIn`（或 `toggleCheckIn` 仅测试用）；`toggleCheckIn` 需确保行映射带 `note`/`completed_at` 不丢失 |
| `loadCategories()` / `findCategory(id)` | 新增 | 返回全部（含 tombstone，供备份/同步预留）；仓库过滤有效 |
| `insertCategory` / `updateCategory` | 新增 | 事务内；名称 trim、长度、唯一校验；`rev/dirty/updated_at` 维护 |
| `deleteCategory(id)` | 新增 | 单事务：清空所有引用该分类的 habits 的 `category_id`（含归档与软删除），并 soft-delete 分类行 |
| `reorderCategories(List<String> orderedIds)` | 新增 | 单事务：按顺序写 `sort_order=i`，仅对有效分类；`rev+1, dirty=1, updated_at=now` |
| `replaceAll({habits, checkIns, categories})` | 改 | 单事务：`DELETE FROM check_ins; DELETE FROM habits; DELETE FROM categories;` 然后按 categories → habits → check_ins 顺序插入；全部 `dirty=1`；`rev<1` 归一到 1；`created_at/updated_at == 0` 用当前时间兜底；打卡 `completed_at = max(completedAtMs, 归一化后的 created_at)`（保证恢复后仍满足 `completed_at ≥ created_at`，见备份文档 6.1） |
| `getMeta` / `setMeta` / `ensureDeviceId` | 保留 | `sound_enabled` 读写走 `getMeta`/`setMeta`（事务外单条写入可接受；或新增 `setMetaInTxn` 作为可选） |
| `export` 相关 | 改 | 见备份文档：需额外 `dao.loadCategories()` |

> 说明：`dao.setMeta` 目前不在事务中，单条 INSERT OR REPLACE 本身原子；`sound_enabled` 使用它即可。

### 4.5 Repository（`lib/state/habit_repository.dart`）

- 缓存新增：`List<Category> _categories`、`Map<String, String> _notes`（仅有效打卡：`habitId → date → note`，或直接缓存 `Map<String, Map<String, CheckIn>>`；保持统计接口同步）。**建议缓存结构**：保留 `_checkIns: Map<String, Set<String>>` 用于现有统计；新增 `_notes: Map<String, Map<String, String>>` 用于详情/历史展示；加载时一次 `loadCheckIns()` 同时填两者。
- Getter：
  - `List<Habit> get activeHabits`（不变）
  - `List<Habit> get archivedHabits`（按分类/创建排序不变）
  - `List<Category> get activeCategories`（`_categories.where(!deleted)` 按 `sortOrder, createdAtMs, id` 排序）
  - `List<Category> get allCategories`（含 tombstone，备份用）
  - `int habitCountInCategory(String id)`（未删除习惯，含归档）
- 方法：
  - `addHabit(...)` / `updateHabit(Habit)`：扩展参数/校验；新增字段由调用方传入；`updateHabit` 在更新前校验分类归属，若无效置 NULL。
  - `checkIn(Habit, DateTime)` → `Future<CheckInResult>`：串行队列 → DAO `checkIn` → 成功后更新 `_checkIns`/`_notes`；已打卡返回 `alreadyChecked=true` 不重复通知？可通知（无变化）或跳过；约定：数据有变化才 `notifyListeners()`。
  - `undoCheckIn(habit, day)`（保留）：软删除、从 `_checkIns` 移除、清 `_notes` 中该日（tombstone 的 `note` 仍保留在 DAO/DB；再次打卡时由 `checkIn` 返回的复活记录提供预填文本，历史列表不显示 tombstone）。
  - `updateCheckInNote(habit, day, note)`：更新 `_notes` 并通知。
  - `noteFor(habit, day)` → `String?`（有效记录才有；无记录返回 null）。
  - `checkInsForHabit(habitId)` → 列表（日期倒序、只含有效记录，供 P7）；`allCheckInRecords()` = **所有未软删除习惯（含已归档习惯）**的有效打卡记录（按日期倒序），用于全部历史页；已软删除习惯的记录不返回（数据仍在库中）。今日、日历、统计仍只使用 `activeHabits`（排除已归档与已删除）。
  - 分类：`addCategory(name)`、`renameCategory(id, name)`、`deleteCategory(id)`（同步把内存 `_habits` 中对应 `categoryId` 置空）、`reorderCategories(ids)`。
  - 设置：`bool get soundEnabled`（缓存自 meta，默认 false；`meta.sound_enabled` 缺失或 `'0'` 均为关闭）、`setSoundEnabled(bool)`（写 meta + 缓存 + 通知）。
  - 备份：`previewBackup` 返回记录扩展为 `({int version, int habitCount, int checkInCount, int categoryCount, bool isEmpty})`；`restoreFromBackup` 传递 categories，空判断三表皆空；`exportBackup` v3。
- 统计方法（`currentStreak`、`longestStreak`、`scheduledCountOn`、`doneCountOn`、`monthSummary`、`completionTrend`）：逻辑不变，但依赖的 `habit.isScheduledOn` 已统一升级；测试需断言 interval 场景。

## 5. 校验规则汇总（保存 + 备份共用）

| 对象 | 规则 |
|---|---|
| 习惯名称 | trim 后 1–20 字 |
| 分类名称 | trim 后 1–20 字；有效分类内唯一（英文大小写不敏感） |
| category_id | NULL 或指向有效（未删除）分类 |
| schedule_type | `weekdays` / `interval` |
| weekdays | 非空整数 1..7；去重排序（`parseWeekdaysStrict` 沿用） |
| interval_days | interval 时 2–365 整数；weekdays 时 NULL |
| start_date | interval 时必填，真实 `yyyy-MM-dd`；weekdays 时 NULL |
| end_date | 可空；非空时真实日期且 ≥ start_date；weekdays 时 NULL |
| precheck_content | ≤500 字；开启时 trim 非空 |
| post_note_enabled | 0/1 |
| encouragement_text | ≤60 字；开启时 trim 非空 |
| check_ins.note | ≤500 字 |
| check_ins.completed_at | 整数毫秒时间戳；有效记录应 ≥ `created_at`（备份恢复归一化后也必须满足，见 `FEATURE_001_BACKUP_V3.md` 6.1）；本地旧数据为 0 时显示回退为 `created_at` |
| check_ins 唯一 | `(habit_id, date)` 唯一；date 为真实日期 |
| 引用完整性 | 打卡必须引用存在的习惯（含 tombstone 习惯也允许——现有校验按全部习惯 id）；习惯的 category_id 必须引用存在的有效分类 |

## 6. 图标集（F01，不占数据库列）

第一阶段 48 个图标（6 类 × 8 个，全部为 Flutter 内置 Material Icons 字形；旧 16 个全部保留）：

| 分类 | 图标（Flutter `Icons.*`） |
|---|---|
| 健康饮食 | favorite, monitor_heart, bed, water_drop, fastfood, local_drink, medication, restaurant |
| 运动放松 | directions_run, fitness_center, directions_bike, pool, sports_basketball, self_improvement, spa, hiking |
| 学习成长 | menu_book, school, edit_note, translate, calculate, science, history_edu, psychology |
| 工作理财 | work_outline, laptop, code, schedule, checklist, lightbulb, task_alt, savings |
| 生活日常 | cleaning_services, laundry, shopping_cart, home, pets, local_florist, phone_iphone, payments |
| 兴趣情绪 | flag, star, sentiment_satisfied, emoji_events, music_note, brush, camera_alt, local_fire_department |

- 存储不变：仍是 `icon_code_point = icon.codePoint`；旧习惯码点必定命中集合。旧 16 个码点需逐个映射验证（见测试计划 C-11），不能只验证图标数量为 48。
- 兼容性注记：规格原表写 `bedtime`，但实现与旧版数据保留 `bed`（codepoint `0xe0d7`），以保证旧习惯图标码点仍命中 48 集合；`bed` 与 `bedtime` 为不同字形，不改变 48 个图标的数量与分组。
- 不新增自定义上传、emoji、颜色表（颜色仍为现有 8 色）。
- 图标决策（已锁定）：使用 Flutter 内置 Material Icons，48 个，保留全部旧 16 个，不要求原创绘制；仓库注明许可（Apache 2.0），不复制竞品素材。

## 7. 打卡前详情 / 日志 / 鼓励语存放位置（任务 3 汇总）

| 内容 | 存放位置 | 基数 | 大小限制 | 进入备份 |
|---|---|---|---|---|
| 打卡前详情 | `habits.precheck_content` | 每习惯 1 条 | 500 字 | 是（v3） |
| 打卡前开关 | `habits.precheck_enabled` | 每习惯 1 个 | 0/1 | 是 |
| 打卡后日志 | `check_ins.note` | 每习惯每天 1 条（随打卡记录） | 500 字 | 是（v3；即使 `deleted_at` 非空也导出） |
| 打卡后日志开关 | `habits.post_note_enabled` | 每习惯 1 个 | 0/1 | 是 |
| 鼓励语开关/文本 | `habits.encouragement_enabled` / `habits.encouragement_text` | 每习惯 1 组 | 60 字 | 是 |
| 成功音效开关 | `meta.sound_enabled` | 每设备 1 个 | '1'/'0' | 否（设备设置，导出只含 `deviceId`） |

- 独立开关互不依赖：四次组合都合法（precheck × post_note）。
- 鼓励语固定文本：同一习惯始终展示同一句；不随机。
- 手动查看/编辑历史日志：不依赖 `post_note_enabled`；入口为完成详情（P6）与历史记录（P7）。
- 第一阶段的 `note` 与打卡记录生命周期绑定：撤销保留，再次打卡复用并保留；不单独建“日志表”。

## 8. 第二阶段积分系统预留原则（任务 4，仅原则）

**第一阶段不创建积分表、不写入任何积分字段、不在备份中增加积分键。** 第二阶段设计积分时必须遵守：

1. **独立流水**：每条奖励/冲销事件有自己的 `id`（UUID），是独立账本行，不以打卡记录 id 作为唯一约束。
2. **撤销冲销原流水**：撤销打卡时，在同一次事务中写入一条对原奖励的冲销流水（`reversal_of = 原流水 id`，负分或反向类型），而不是删除或改写原流水。
3. **再次打卡生成新流水**：同一天再次打卡必须允许生成新的奖励流水，并引用同一 `check_in_id`；因此**不得**使用 `UNIQUE(check_in_id)`（这一点与 `SHINEDAY_RE` 中发现的小习惯账本问题相反）。
4. **幂等**：流水表增加业务幂等键，例如 `event_key`（如 `reward:{check_in_id}:{check_in_rev}` 或 `checkin:{check_in_id}:rev:{rev}:reward`）并加 `UNIQUE(event_key)`；重复处理同一事件不会产生第二条流水。`check_in_rev` 或独立事件序号用于区分“撤销后再次打卡”的新事件。
5. **同一事务**：打卡/撤销、奖励/冲销、余额派生必须在同一个 SQLite 事务内提交；失败整体回滚。
6. **余额与历史**：余额可由流水聚合（`SUM(delta)`）或维护快照，但必须能由流水重算校验；历史页面按流水时间倒序展示奖励/冲销/消费类型。
7. **备份恢复与异常修复**：积分表进入下一版备份（如 v4），恢复时按打卡/流水一致性校验；提供本地“重算/校验”功能，若发现孤立流水或余额不一致，以流水为准重算并记录修复日志；tombstone 流水保留。
8. **数据模型草案（仅示意，不在本阶段实现）**：`point_entries(id PK, habit_id, check_in_id, date, kind, delta, event_key UNIQUE, reversal_of_entry_id NULL, created_at, rev, dirty, deleted_at)`。撤销补偿流水与再次打卡奖励流水都引用同一 `check_in_id`，靠 `id`/`event_key`/`reversal_of` 区分。
9. **测试原则**：至少覆盖“打卡→撤销→再打卡”产生 3 条流水且余额正确；重复触发同一事件不重复记账；备份往返后余额一致；恢复失败回滚；删除习惯/归档不改变积分流水。

## 9. 本轮不改动声明

本轮（FEATURE-001-REV-001）仅新增 `docs/feature-001/` 文档；以下文件均**未修改**：`lib/**`、`test/**`、`android/**`、`docs/db-schema.md`、`pubspec.yaml`。实际开发阶段才更新 `docs/db-schema.md` 并编写迁移测试。
