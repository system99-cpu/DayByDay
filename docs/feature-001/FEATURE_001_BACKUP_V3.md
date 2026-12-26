# FEATURE_001_BACKUP_V3 · 备份格式 v3 设计

> 基线：DayByDay `37d2ec0`，备份信封 v2（`BackupCodec.currentVersion = 2`，兼容 v1 导入）。  
> 本次新增字段与分类表后，备份升级为 **v3**；数据库 schema 同步升为 v2。  
> 相关文件（未来开发时修改）：`lib/db/backup_codec.dart`、`lib/db/habit_dao.dart`、`lib/state/habit_repository.dart`、`lib/pages/settings_page.dart`、`test/backup_*_test.dart`。

## 1. v3 备份结构

```json
{
  "version": 3,
  "data": {
    "habits": [
      {
        "id": "uuid",
        "name": "早起",
        "iconCodePoint": 58623,
        "colorValue": 4285750527,
        "weekdays": [1, 2, 3, 4, 5, 6, 7],
        "reminder": "07:00",
        "note": "旧备注",
        "createdAtMs": 1766300000000,
        "updatedAtMs": 1766300000000,
        "archived": false,
        "rev": 3,
        "dirty": true,
        "deletedAt": null,

        "categoryId": "cat-uuid-or-null",
        "scheduleType": "interval",
        "intervalDays": 2,
        "startDate": "2026-12-21",
        "endDate": null,
        "precheckEnabled": true,
        "precheckContent": "先喝水，再做 5 分钟拉伸",
        "postNoteEnabled": true,
        "encouragementEnabled": true,
        "encouragementText": "每天一小步，也是在前进。"
      }
    ],
    "checkIns": [
      {
        "id": "uuid",
        "habitId": "uuid",
        "date": "2026-12-21",
        "createdAtMs": 1766300000000,
        "completedAtMs": 1766300000000,
        "updatedAtMs": 1766300000000,
        "rev": 1,
        "dirty": true,
        "deletedAt": null,
        "note": "今天状态不错"
      }
    ],
    "categories": [
      {
        "id": "cat-uuid",
        "name": "健康",
        "sortOrder": 0,
        "createdAtMs": 1766300000000,
        "updatedAtMs": 1766300000000,
        "rev": 1,
        "dirty": true,
        "deletedAt": null
      }
    ],
    "meta": { "deviceId": "uuid" }
  }
}
```

### 1.1 结构说明

- `version`：整数 `3`。
- `data.habits`：数组，字段 = 旧 v2 全部字段 + 10 个新字段（见 `FEATURE_001_DATA_MODEL.md` 2.1）。
- `data.checkIns`：数组，字段 = 旧 v2 全部字段 + `note` + `completedAtMs`（最近一次有效打卡时间；首次打卡等于 `createdAtMs`）。
- `data.categories`：数组，**v3 必填**（可为 `[]`）；包含有效与软删除（tombstone）分类，字段见上。
- `data.meta`：与 v2 相同，可选，仅导出 `deviceId`，导入不依赖、不校验其内容。`sound_enabled` 等设备设置**不导出**。
- **全量导出**：与 v2 一样包含 `deleted_at` 非空的习惯、打卡、分类 tombstone，以保证同步预留语义与完整恢复。
- 键名风格沿用 v2 的 camelCase（`iconCodePoint`、`createdAtMs`、`deletedAt`、`categoryId` 等）。

## 2. 版本兼容矩阵

| 备份版本 | 新版本应用（v3 代码）导入 | 旧版本应用（v2 代码，当前线上）导入 |
|---|---|---|
| v1（信封 / 扁平 / 缺 id 等旧格式） | 支持；缺省新字段按默认值补齐 | 支持（不变） |
| v2（当前格式） | 支持；缺省分类与所有新字段按默认值补齐，`note=''` | 支持（不变） |
| v3（本次） | 支持（严格校验，见第 3 节） | **不支持**：现有 `_decode` 抛出 `FormatException('不支持的备份版本: 3')`，界面提示“导入失败：备份文本格式不正确” |
| v4+ / 其它 | 拒绝：`不支持的备份版本: X` | 拒绝 |

### 2.1 升级后行为

- 新版本导出始终是 `version: 3`；不再导出 v2。
- 新版本可导入任何 v1/v2/v3；**旧版本不能导入 v3**，这是单向兼容。
- 用户提示（必须实现）：
  - 导出备份弹窗说明文字改为：“备份格式 v3，包含分类、周期、打卡前详情、日志与鼓励语。请使用本版本或更新版本导入；旧版本应用无法导入 v3 备份。”
  - 导出文本中的 `"version":3` 本身可见。
  - 导入弹窗说明：“支持 v1 / v2 / v3 备份；导入前会先校验，校验通过后覆盖当前全部数据。”
  - 设置页/关于可显示“备份格式 v3 · 数据库 schema v2”。
  - CHANGELOG 明确写出不向下兼容。
- 未找到“降级导出 v2”的能力，不设计（v3 新数据无法无损降级为 v2；可由新版导入后重新导出 v3）。

## 3. v1 / v2 / v3 导入策略与字段默认值

### 3.1 版本识别（沿用并扩展现有 `_decode`）

| 输入 | 识别结果 |
|---|---|
| 无 `version` 键 | v1（若有 `data` 用 `data`，否则根对象） |
| `version == 1` | v1（同上信封/扁平） |
| `version == 2` | v2；必须含 `data` 对象；`checkIns` 必须是数组 |
| `version == 3` | v3；必须含 `data` 对象；`habits`/`checkIns`/`categories` 必须都是数组（缺任一 → 拒绝） |
| `version` 非整数（含字符串、null） | 拒绝 |
| 其他整数 | 拒绝 `不支持的备份版本: X` |
| `{}`、非 JSON、根非对象 | 拒绝 |

> 现有测试 `拒绝未知版本 3` 是 v2 时代的断言：开发阶段需改为“拒绝未知版本 4”，并新增 v3 合法/非法用例。此变更需在提交说明中明确列出。

### 3.2 缺省字段默认值

| 来源 | 缺失的新字段处理 |
|---|---|
| v1 / v2 习惯 | `categoryId = null`；`scheduleType = 'weekdays'`；`intervalDays = null`；`startDate = null`；`endDate = null`；`precheckEnabled = false`；`precheckContent = ''`；`postNoteEnabled = false`；`encouragementEnabled = false`；`encouragementText = ''` |
| v1 / v2 打卡 | `note = ''`；`completedAtMs = createdAtMs` |
| v1 / v2 分类 | 无分类数据 → `categories = []`（允许；旧备份导入后所有习惯未分类） |
| v3 习惯（新增字段缺失） | 同上默认值（向前兼容未来字段演进）；**出现但类型/值非法则拒绝** |
| v3 打卡（`note` / `completedAtMs` 缺失） | `note = ''`；`completedAtMs` 缺失或 null 时取 `createdAtMs`；出现但非整数则拒绝；小于 `createdAtMs` 时不拒绝，恢复时按 6.1 公式归一化（`completed_at = max(effectiveCompletedAtMs, effectiveCreatedAt)`） |
| v3 分类（字段缺失） | 全部字段必填（无默认；缺任一 → 拒绝） |

- 旧 v1/v2 核心字段校验保持原样（`id`、`name`、`iconCodePoint`、`colorValue`、`weekdays`、`reminder`、`note`、时间戳、`rev`、`dirty`、`deletedAt` 等），不放松任何既有规则。
- v1/v2 习惯中的 `weekdays` 必须是合法非空 1..7（与现有 `parseWeekdaysStrict` 一致）。

### 3.3 v3 新增字段校验（写库前完成，任一失败拒绝整份备份）

**习惯：**

| 字段 | 校验 |
|---|---|
| `categoryId` | 缺失/null → null；否则必须是非空 String，且必须匹配 `categories` 中存在且 `deletedAt == null` 的分类 id（含 tombstone 习惯的引用同样要求指向有效分类，因为删除分类会清空所有引用） |
| `scheduleType` | 缺失 → `'weekdays'`；存在必须为 `'weekdays'` 或 `'interval'` |
| `intervalDays` | 缺失/null → null；`weekdays` 时必须为 null；`interval` 时必须是 2–365 的 int |
| `startDate` | 缺失/null → null；`weekdays` 时必须为 null；`interval` 时必须为 String 且是真实 `yyyy-MM-dd` 日期 |
| `endDate` | 缺失/null → null；`weekdays` 时必须为 null；`interval` 时若非 null：真实日期且字符串比较 `endDate >= startDate`（`yyyy-MM-dd` 定长格式可直接比较） |
| `precheckEnabled` | 缺失 → false；存在必须为 bool |
| `precheckContent` | 缺失/null → `''`；存在必须为 String，长度 ≤ 500；若 `precheckEnabled == true` 则 `trim()` 后非空（否则拒绝） |
| `postNoteEnabled` | 缺失 → false；存在必须为 bool |
| `encouragementEnabled` | 缺失 → false；存在必须为 bool |
| `encouragementText` | 缺失/null → `''`；存在必须为 String，长度 ≤ 60；若 `encouragementEnabled == true` 则 `trim()` 后非空 |

**打卡：**

| 字段 | 校验 |
|---|---|
| `note` | 缺失/null → `''`；存在必须为 String，长度 ≤ 500 |
| `completedAtMs` | 缺失/null → 取 `createdAtMs`；存在必须为 int（毫秒时间戳；非整数 → 拒绝）；允许小于 `createdAtMs`，不因此拒绝备份，恢复时按 6.1 公式归一化：`effectiveCreatedAt = createdAtMs > 0 ? createdAtMs : nowMs`，`effectiveCompletedAtMs = completedAtMs > 0 ? completedAtMs : effectiveCreatedAt`，`completed_at = max(effectiveCompletedAtMs, effectiveCreatedAt)`，保证 `0 < created_at <= completed_at` |
| 其余核心字段 | 与 v2 完全一致：id/habitId 非空、date 真实日期、时间戳 int、rev int、dirty bool、deletedAt int?；重复 id、重复 `(habitId, date)`、孤儿 habitId 均拒绝 |

**分类：**

| 字段 | 校验 |
|---|---|
| `id` | 非空 String；全表唯一（含 tombstone） |
| `name` | 非空 String；`trim()` 后长度 1–20；`trim()` 后名称在有效分类（`deletedAt == null`）中唯一（英文大小写不敏感，如 `Study` 与 `study` 视为重名） |
| `sortOrder` | int（负数/重复允许，读取时稳定排序；不因排序号重复拒绝整份备份） |
| `createdAtMs` / `updatedAtMs` | int；0 允许（恢复时以当前时间兜底，沿用 habits/checkIns 行为） |
| `rev` | int；<1 时恢复规范为 1（沿用现有行为） |
| `dirty` | bool |
| `deletedAt` | 必须存在；null 或 int |

**跨表引用与重复：**

- 习惯 `categoryId` 必须引用本备份 `categories` 中存在的有效分类；分类本身允许是 tombstone（只是不能被引用）。非法引用 → 拒绝：“习惯引用了不存在的分类: X”/“习惯引用了已删除的分类: X”。
- 打卡引用的 `habitId` 必须在 `habits` 中（含 tombstone 习惯，与现有规则一致）→ 否则拒绝“打卡记录引用了不存在的习惯”。
- 重复习惯 id、重复打卡 id、重复 `(habitId, date)`、重复分类 id、有效分类重名 → 拒绝。
- 孤儿/悬空检查在内存解析阶段全部完成，**任何拒绝都不触碰数据库与缓存**（沿用现有 `previewBackup` 只读、`restoreFromBackup` 写前解析的结构）。

## 4. 空备份保护

- `isEmpty` 定义扩展为：`habits.isEmpty && checkIns.isEmpty && categories.isEmpty`（均为解析后的全量列表，包含 tombstone）。
- 仅含分类的备份不算空（导入会清空现有习惯与打卡，应由用户正常确认，而不是空备份二次确认）；仅含 tombstone 的备份也不算空。
- `restoreFromBackup(raw, allowEmpty: false)`：空备份抛 `FormatException('备份为空，不包含任何习惯、打卡记录或分类')`。
- 设置页 `previewBackup` 返回 `isEmpty == true` 时仍弹“确认清空数据？”二次确认，文案更新为“该备份不包含任何习惯、打卡记录或分类，继续导入将清空当前全部数据。”；确认后调用 `restoreFromBackup(text, allowEmpty: true)`。预检与恢复必须使用同一输入文本变量（现有约束保持）。
- `previewBackup` 返回摘要扩展：`version`、`habitCount`、`checkInCount`、`categoryCount`、`isEmpty`。导入预检弹窗**必须展示**四项：版本、习惯数、打卡数、分类数（规格与测试 D-12 一致，不允许省略）。

## 5. 导出（`BackupCodec.export`）

- `currentVersion = 3`。
- 从 DAO 读取：`loadHabits()`（含 tombstone）、`loadCheckIns()`（含 tombstone）、`loadCategories()`（含 tombstone）、`getMeta('device_id')`。
- 组装顺序：`habits` → `checkIns` → `categories` → `meta`；每条打卡写出 `note` 与 `completedAtMs`（本地旧数据 `completed_at` 为 0 时按 `created_at` 写出）；JSON 编码 `jsonEncode`（不要求字段顺序稳定，但建议固定）。
- 导出不写 `sound_enabled`；`meta` 仍可选且只写 `deviceId`。
- 文本体积：相比 v2 增加分类 + 每习惯 10 字段 + 每打卡 note 与 completedAtMs；仍用复制到剪贴板的文本方案。若体积过大（如数千条历史），属于既有文本备份方式的限制（文件导出不在本阶段）。
- 导出失败（DB 异常）：抛异常，界面 SnackBar 提示失败，不展示半截文本。

## 6. 恢复（`restoreFromBackup` → `replaceAll`）

### 6.1 流程

1. `_mutate` 串行队列内执行（沿用）。
2. `BackupCodec.parse(raw, nowMs)`：完整解析 + 校验（不改库、不改缓存）。
3. 空备份规则检查（第 4 节）。
4. `dao.replaceAll(habits, checkIns, categories)`：**单个 SQLite 事务**内：
   - `DELETE FROM check_ins;`
   - `DELETE FROM habits;`
   - `DELETE FROM categories;`
   - 按 `categories` → `habits` → `check_ins` 顺序插入（逻辑外键安全；分类先于习惯）。
   - 每行 `dirty` 置 1；`rev < 1` 归 1；`created_at/updated_at == 0` 用当前时间（`nowMs`）兜底（分类同规则）；`deleted_at` 按备份保留。
   - **时间归一化不变量：** 先算 `effectiveCreatedAt = (createdAtMs > 0) ? createdAtMs : nowMs`；再算 `completed_at = max(effectiveCompletedAtMs, effectiveCreatedAt)`，其中 `effectiveCompletedAtMs = (completedAtMs > 0) ? completedAtMs : effectiveCreatedAt`。即旧备份 `createdAtMs=0` 且 `completedAtMs` 缺失/为 0 时，两列都写成 `nowMs`；`completedAtMs` 小于兜底后的 `created_at` 时向上取 `created_at`。保证入库后对每条有效与 tombstone 打卡均满足 `completed_at ≥ created_at`，且显示时间不为 0。
   - 插入使用 `ConflictAlgorithm.replace`（解析阶段已保证无重复冲突）。
   - `meta` 不恢复（保留本机 `device_id`、`migrated_from_prefs`、`sound_enabled`、`schema_version`）。
5. 事务提交后 `_reload()` 刷新内存（习惯、分类、打卡、日志映射），再 `notifyListeners()`。
6. 任一步异常：事务回滚，原始三表数据保持不变；`_reload()` 不执行，缓存与界面保持原状；异常向上抛给 UI，显示“导入失败：数据写入异常，原数据保持不变”（沿用现有文案）。解析/校验异常在写库前抛出，显示“导入失败：备份文本格式不正确”（可附具体原因）。

### 6.2 现有 v2 `replaceAll` 的修改点

- 清空表由 2 张扩为 3 张（新增 `categories`）。
- 增加 categories 插入循环（在 habits 之前）。
- 行映射包含新列、`note` 与 `completed_at`。
- 方法签名扩展：`replaceAll({required List<Habit> habits, required List<CheckIn> checkIns, required List<Category> categories})`；现有调用仅仓库层，同步更新。

### 6.3 恢复后一致性说明

- 恢复后所有记录 `dirty=1`（无论原值），与原语义一致。
- 恢复后 `sound_enabled` 保持本机当前值。
- 恢复后每条打卡满足 `0 < created_at ≤ completed_at`（零时间戳已按 6.1 归一化，见测试计划 D-15）。
- 恢复后分类与习惯引用关系由备份校验保证有效；软删除分类（tombstone）存在但不会被习惯引用；tombstone 习惯/打卡原样恢复。
- 恢复后统计/连续天数/日历即时按恢复的周期字段重算（内存缓存重建）。

## 7. 迁移/兼容相关边界

| 场景 | 行为 |
|---|---|
| 把 v2 时代的旧测试“拒绝未知版本 3”直接保留不改 | 会失败——必须将该断言改为 v4 拒绝，并新增 v3 接受用例（见测试计划 D 组） |
| 旧版本应用（v2 代码）导入 v3 | 现有 `_decode` 抛“不支持的备份版本: 3”，UI 显示“导入失败：备份文本格式不正确”。新版导出弹窗已提前告知不可降级；无需也无法修改旧版 |
| v3 备份中 `categories` 缺失 | 拒绝（v3 必填），而不是当成空数组——避免“v3 文件被截断”被静默接受 |
| v3 备份中 habits/checkIns 缺失 | 拒绝（沿用 v2 必填规则） |
| 分类被删除（tombstone）但习惯仍引用 | 拒绝（“引用了已删除的分类”）；常规导出不会出现此情况（删除分类时已清空所有引用） |
| 备份中只有类别没有习惯/打卡 | 不算空；导入将覆盖现有数据（清空习惯/打卡并写入分类） |
| 空库导出 | 合法 v3：`habits:[], checkIns:[], categories:[]`；恢复时默认被空备份保护拒绝 |
| 备份文本粘贴含首尾空白 | 现有 UI `trim()`；解析器不额外修改内部文本 |
| 重复字段/未知额外字段 | 未知额外字段忽略（与现有 v2 行为一致）；已知字段类型/值非法拒绝 |

## 8. 未来备份演进预留

- 第二阶段积分若加入，需升级为 **v4**：新增 `pointEntries` 数组并定义 v4 校验；v1/v2/v3 导入时积分视为空。不得在 v3 中偷偷塞额外必需字段。
- 任何新增字段都应遵循“导出必写、导入缺失给默认值（若语义允许）或明确必填”的规则，并保留 tombstone 与整库覆盖语义。

## 9. 验收清单（备份部分）

- [ ] 新库/迁移库导出为 v3，含 habits 新字段、checkIns.note、categories（含 tombstone）。
- [ ] v3 往返：导出 → 清空/换库 → 导入 → 习惯字段、周期、分类、日志、`completedAtMs`、归档、软删除状态、tombstone 全部一致；dirty 全为 1；本机 sound 开关不变。
- [ ] v1（信封/扁平/缺 id/deleted:true）与 v2 备份导入成功，新字段取默认值（打卡 `completedAtMs = createdAtMs`），旧行为不变。
- [ ] 零时间戳备份（`createdAtMs=0` 且 `completedAtMs` 缺失/为 0/小于兜底值）恢复后 `created_at > 0` 且 `completed_at ≥ created_at`（D-15）。
- [ ] 非法 v3（分类缺失、非法分类引用、已删除分类引用、重名有效分类、重复 id、非法 N/开始日/结束日、开启详情却内容为空、开启鼓励语却文本为空、超长文本、note 非字符串、孤儿打卡、重复打卡）全部在写库前拒绝，现有数据与缓存不变，监听器不通知。
- [ ] v4 拒绝；空备份保护覆盖三表；仅分类备份不算空；恢复失败（触发器）回滚后三表与缓存不变。
- [ ] 设置页导出/导入说明包含 v3 单向兼容提示；导入预检弹窗必须展示版本、习惯数、打卡数、分类数。
