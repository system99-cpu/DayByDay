# 本地数据库 Schema 与迁移设计（v1）

> 第一阶段（单机 SQLite）设计稿。目标：可靠保存本地数据，并为未来多端同步预留字段与语义；本阶段不实现任何同步。

## 1. 数据库文件

- 路径：`getApplicationDocumentsDirectory()/daily_habit.db`（Android 私有目录，卸载即清除）。
- 引擎：`sqflite`，`version: 1`，`onCreate` 建表，`onUpgrade` 预留迁移入口（当前为空实现）。
- 本阶段不实现导出数据库二进制文件；备份使用 `exportBackup()` 的 JSON 信封。

## 2. 表结构

### 2.1 `habits`

| 列 | 类型 | 约束 | 说明 |
|---|---|---|---|
| `id` | TEXT | PK | UUID v4（`uuid` 包） |
| `name` | TEXT | NOT NULL | 习惯名 |
| `icon_code_point` | INTEGER | NOT NULL | Material 图标码点 |
| `color_value` | INTEGER | NOT NULL | ARGB 颜色 |
| `weekdays` | TEXT | NOT NULL | 逗号分隔 1..7，例如 `1,2,3` |
| `reminder` | TEXT | NOT NULL DEFAULT '' | `HH:mm`，仅保存，不触发通知 |
| `note` | TEXT | NOT NULL DEFAULT '' | 备注 |
| `archived` | INTEGER | NOT NULL DEFAULT 0 | 归档标记（0/1） |
| `created_at` | INTEGER | NOT NULL | 毫秒时间戳 |
| `updated_at` | INTEGER | NOT NULL | 毫秒时间戳 |
| `rev` | INTEGER | NOT NULL DEFAULT 1 | 记录修订号，每次本地写 +1 |
| `dirty` | INTEGER | NOT NULL DEFAULT 1 | 有未同步变更（0/1） |
| `deleted_at` | INTEGER | NULL | 软删除时间，NULL 表示未删除 |

索引：`idx_habits_deleted_at (deleted_at)`，用于过滤活跃习惯。

### 2.2 `check_ins`

| 列 | 类型 | 约束 | 说明 |
|---|---|---|---|
| `id` | TEXT | PK | 独立 UUID，便于按条同步 |
| `habit_id` | TEXT | NOT NULL | 关联 habits.id（逻辑外键，不建 FK 级联，便于同步乱序写入） |
| `date` | TEXT | NOT NULL | 本地自然日 `yyyy-MM-dd` |
| `created_at` | INTEGER | NOT NULL | 首次打卡时间 |
| `updated_at` | INTEGER | NOT NULL | 最近修改时间 |
| `rev` | INTEGER | NOT NULL DEFAULT 1 | 修订号 |
| `dirty` | INTEGER | NOT NULL DEFAULT 1 | 未同步标记 |
| `deleted_at` | INTEGER | NULL | tombstone；撤销打卡不物理删除 |

约束：`PRIMARY KEY (id)`，`UNIQUE (habit_id, date)`，`INDEX (habit_id)`。
唯一键保证“同一习惯同一天只有一条记录”；软删除后再次打卡复用同一条并清空 `deleted_at`、递增 `rev`。

### 2.3 `meta`

| 列 | 类型 | 约束 | 说明 |
|---|---|---|---|
| `key` | TEXT | PK | 键 |
| `value` | TEXT | NOT NULL | 值 |

预置键：
- `device_id`：首次打开生成 UUID v4，未来同步标识来源设备。
- `schema_version`：冗余记录当前 schema 版本（与 SQLite `PRAGMA user_version` 同值）。
- `migrated_from_prefs`：迁移完成标记（`1` 表示已从 SharedPreferences 导入过）。

## 3. 写入规则

- 所有修改通过 `Database.transaction` 包裹，保证记录 + 修订号原子更新。
- 新增：`rev=1, dirty=1, deleted_at=NULL`。
- 修改：`rev=rev+1, dirty=1, updated_at=now`。
- 软删除：`deleted_at=now, updated_at=now, rev=rev+1, dirty=1`。
- 打卡撤销：同一条记录置 `deleted_at`，不物理删除；打卡恢复：置 NULL 并递增 `rev`。
- 查询活跃习惯：`WHERE deleted_at IS NULL AND archived=0`。
- 打卡有效：`WHERE habit_id=? AND date=? AND deleted_at IS NULL`。
- 归档不是删除，`archived` 单独字段，不改变同步语义（仍参与同步）。

## 4. 备份信封 v2

```json
{
  "version": 2,
  "data": {
    "habits": [ { "...habit 全字段..." } ],
    "checkIns": [ { "...checkIn 全字段..." } ],
    "meta": { "deviceId": "..." }
  }
}
```

- v2 包含全部同步预留字段（id、createdAt、updatedAt、rev、dirty、deletedAt）。
- v2 的 `meta` 为可选元数据（`export()` 会写出 `{"deviceId": ...}`）；恢复流程不依赖它，导入校验不要求该字段存在，也不校验其内容。
- `exportBackup()` 从 SQLite 查询组装（含软删除 tombstone 记录，便于完整备份）。
- `restoreFromBackup()` 整库覆盖：清空三表后在单事务内导入；导入后所有记录 `dirty=1`（视为本地最新，待未来同步）。
- 兼容 v1（旧 SharedPreferences 备份）：v1 无 `rev/dirty/deletedAt`，导入时补默认值 `rev=1, dirty=1, deletedAt=null`；支持 v1 信封与两种扁平格式；`deleted:true` 转为 tombstone。
- 导入前校验（写库之前完成）：检查版本与结构、v2 必填字段及类型、v1 必填 `name`/`weekdays`、weekdays 为非空 1..7 整数（去重排序）、真实日历日期 `yyyy-MM-dd`、重复习惯 id、重复打卡 id、重复 `(habitId,date)`、孤儿打卡（引用不存在的习惯）。
- 空备份保护：`previewBackup()` 只读预检并返回摘要；`restoreFromBackup(raw, {allowEmpty = false})` 默认拒绝合法但完全为空的备份；设置页在空备份时弹出“确认清空数据？”二次确认，预检与恢复使用同一输入文本。
- 写入异常：事务回滚，缓存不提前修改，异常向上抛出。

## 5. SharedPreferences → SQLite 一次性迁移

旧数据位于 key `daily_habit_data_v1`，格式为 `{"version":1,"data":{"habits":[...],"checkIns":{habitId:[dateKey...]}}}`。

流程（`Migrator.run`，在打开数据库后、读取数据前执行一次）：

1. 查 `meta.migrated_from_prefs`；若为 `1`，直接返回。
2. 读取 SharedPreferences 旧 key；若不存在或为空，写 `migrated_from_prefs=1` 并返回（视为全新安装）。
3. 解析并校验旧 JSON（失败则**不写**完成标记，记录错误状态 `legacyMigrationError`，旧数据原样保留，下次启动重试；UI 提示“旧数据仍保留，但尚未迁入当前数据库”）。只新增 weekdays 校验：缺失键保持默认每天，显式空数组/非整数/越界拒绝。数据库写入异常不当作格式错误，事务回滚并向上抛出。
4. 在**单个 SQLite 事务**内插入全部 habits 与 checkIns：
   - id 若为空则生成新 UUID；其余字段按 v1 → v2 补默认值。
   - 插入时 `INSERT OR IGNORE`，保证中途失败回滚后可重复执行且不产生重复。
5. 事务提交后，才写入 `migrated_from_prefs=1`。
6. **SharedPreferences 旧 key 不删除**（保守策略），保留作灾难恢复。

可重复性保证：
- 事务失败 → SQLite 自动回滚，`migrated_from_prefs` 未写入，旧 key 仍在，下次启动重跑。
- 重复运行 → 第 1 步命中标记直接跳过；即使标记丢失，`INSERT OR IGNORE` 也不会重复。

## 6. 备份恢复 vs 远程合并（语义分离）

| 方法 | 语义 | 本阶段 |
|---|---|---|
| `restoreFromBackup(String raw)` | 整库替换：清空三表 → 事务内导入 v1/v2 备份 → 全部 `dirty=1` | 实现 |
| `exportBackup()` | 从 SQLite 查询组装 v2 信封 | 实现 |
| `mergeFromRemote(String raw)`（预留接口） | 按记录合并：`id` 主键（checkIns 用 `(habit_id, date)`），比较 `rev`/`updated_at`，保留 tombstone | 只留接口，本阶段不实现 |

## 7. 仓库层异步化

- `HabitRepository` 内部全部 `await` DAO 的异步调用，UI 不感知（现有 `watch` 用法不变）。
- 写操作经 `_mutate` 串行队列避免并发交错，每个操作内部仍是 SQLite 事务。
- 内存缓存 `_habits` 与 `_checkIns`，保持统计方法同步签名不变（`currentStreak`、`monthSummary` 等）；每次写操作后刷新缓存并 `notifyListeners()`。
- 页面不直接改 SQLite，不因本次改造调整 UI。

## 8. 本阶段不做

本地通知触发、WebDAV、Supabase、账号、积分/成就/主题/小组件、iOS。
