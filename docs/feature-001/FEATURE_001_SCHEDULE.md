# FEATURE_001_SCHEDULE · 自定义周期规则与统一计算逻辑

> 范围：F03 自定义周期（每隔 N 天）。保留现有“每周指定星期”规则。  
> 竞品参考：Android 应用「小习惯」Small Daily 7.1.4（`com.android.yzd.habit`）的“自定义周期”使用“从开始日期起每 N 天滚动”；DayByDay 借鉴其“开始日期锚定”思路，但保留自己的星期多选，且不照搬每月/每年。  
> 本文定义第一阶段唯一的“计划日”判定规则，今日页、日历、统计、连续天数、补卡、历史记录提示全部复用。

## 1. 数据字段（详见 `FEATURE_001_DATA_MODEL.md`）

| 字段 | 类型 | 说明 |
|---|---|---|
| `weekdays` | TEXT NOT NULL | 既有字段，逗号分隔 1..7。星期模式为实际选中的星期；间隔模式下**保留原值**作为占位（不重新写入，也不改成全星期），**不参与计算**，但必须保持“非空 1..7 合法列表”，以兼容旧校验 |
| `schedule_type` | TEXT NOT NULL DEFAULT 'weekdays' | `'weekdays'` 或 `'interval'`；其他值非法 |
| `interval_days` | INTEGER NULL | 仅 `interval` 模式必填，整数 2–365 |
| `start_date` | TEXT NULL | 仅 `interval` 模式必填，`yyyy-MM-dd` 本地自然日 |
| `end_date` | TEXT NULL | 仅 `interval` 模式可选，`yyyy-MM-dd`；为空表示永不结束；非空时不得早于 `start_date` |

**不变量（保存、迁移、备份校验均执行）：**

- `schedule_type='weekdays'`：`interval_days IS NULL`、`start_date IS NULL`、`end_date IS NULL`；`weekdays` 非空且全部 1..7。
- `schedule_type='interval'`：`interval_days ∈ [2,365]`；`start_date` 非空且为真实日历日期；`end_date` 为空或真实日期且 `end_date ≥ start_date`；`weekdays` 仍为非空 1..7（占位）。
- 旧习惯（迁移与 v1/v2 备份导入）统一得到：`schedule_type='weekdays'`，其余四个新字段为 NULL，`weekdays` 原值不变。

## 2. 计划日统一判定

定义在 `Habit.isScheduledOn(DateTime day)`（`lib/models/habit.dart`），所有页面与统计只调用它（以及基于它的聚合函数），不得各自复制日期比较逻辑。

```dart
bool isScheduledOn(DateTime day) {
  final d = dateOnly(day); // 只保留本地年月日
  if (scheduleType == 'interval') {
    final n = intervalDays;
    final start = _parseDateKeyOrNull(startDate);
    if (n == null || n < 2 || n > 365 || start == null) return false; // 非法数据防御
    if (d.isBefore(start)) return false;
    final end = _parseDateKeyOrNull(endDate);
    if (end != null && d.isAfter(end)) return false;
    return daysBetween(start, d) % n == 0; // daysBetween(start, day) = UTC(day) - UTC(start)，正向日历日差
  }
  // weekdays 模式（含未知 scheduleType 的旧数据按 weekdays 处理？——否：未知类型由校验拦截；
  // 模型内未知类型安全回退为 weekdays 判定）
  return weekdays.contains(d.weekday);
}
```

### 2.1 日期差算法（关键）

- `daysBetween(start, day)` 定义为**正向日历日差**：`daysBetween = UTC(day) - UTC(start)`，即从开始日期到目标日期的整天数（开始日为 0，之后为正）。不能直接用本地 `DateTime.difference` 的小时数除以 24（夏令时/历史时区会导致 23/25 小时日）。
- 实现：`DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays`；输入均为本地年月日，只用于计算日期间隔，不把本地日期转换成 UTC 时间戳去比较；输出恒为整天数。
- 结果非负由 `d.isBefore(start)` 保证；`mod` 对 0 得 0。
- 时间无关：`DateTime(2026,12,21,23,59)` 与 `DateTime(2026,12,21,0,0)` 同为计划日。

### 2.2 N 的合法范围

- 整数 **2–365（含）**。
- N=1 不存储：UI 中用户选“每天”走星期模式；保存/导入时出现 N=1 一律视为非法并拒绝（提示“周期天数需在 2–365 之间；每天请选择按星期”）。
- 非整数、负数、0、>365、null 均非法。

### 2.3 开始日期规则

- 间隔模式必填；可以是过去、今天或未来。
- 默认值：在编辑页从“按星期”切换到“每隔 N 天”时，若开始日期为空，预填“今天”（仅 UI 默认，用户可改）。
- 开始日期之前永不算计划日。
- 开始日期本身是第 0 个周期日（计划日）：`daysBetween(start, start)=0`，`0 % N == 0` → 必为计划日。
- 开始日期为未来时：今天不显示该习惯；到开始日期当天（且满足 `(d-start)%N==0`）才出现。

### 2.4 结束日期规则

- 可选；为空表示永不结束。
- 非空时必须 `end_date ≥ start_date`；`end_date` 当天若满足 `(d-start)%N==0` 仍为计划日；`end_date` 之后永不算计划日。
- 结束日期后：习惯仍在“活跃习惯”中（未归档、未删除），只是没有计划日；连续天数计算时忽略非计划日；日历/统计不产生应打卡次数；入编辑页可修改结束日期或改回星期模式恢复打卡。
- 第一阶段结束日期仅对 `interval` 生效；`weekdays` 模式保存/备份时该字段必须为 NULL。

## 3. 编辑周期规则

| 操作 | 历史打卡 | 未来计划日 | 字段处理 |
|---|---|---|---|
| 修改 N（interval→interval） | 全部保留，不删除、不改日期 | 立即按新的 N 与同一 `start_date` 计算 | 仅更新 N |
| 修改开始日期 | 全部保留 | 按新开始日期重新计算 | 更新 start_date |
| 修改/清除结束日期 | 全部保留 | 按新结束日期 | 更新 end_date |
| interval → weekdays | 全部保留 | 按 weekdays 重新计算 | 清空 `interval_days/start_date/end_date` 为 NULL |
| weekdays → interval | 全部保留 | 按 N + start_date 计算 | 写入 N；`weekdays` 保持原值（占位）；start_date 默认今天，用户可改；end_date 默认 NULL |
| 修改 weekdays 选项 | 全部保留 | 按新星期 | 仅更新 weekdays |

**编辑周期后不重写历史、不删除历史打卡、不重新归组历史日期。** 历史记录中的打卡事实保持不变。

**保存后的用户提示（必须实现）：** 编辑周期保存成功后，用 SnackBar 告知用户：“周期已更新；历史打卡已保留，完成率与连续天数将按新周期重新计算。” 避免用户误以为历史统计丢失或突然变化。

**历史打卡与新周期不一致的处理：**

- 某条历史打卡若落在“按新规则不是计划日”的日期：
  - 数据保留在 `check_ins` 与备份中（含 `note`、tombstone 状态）；
  - 今日/日历的“应打卡”不包含该日；该日统计中不计入 scheduled，也不计入 done（与现有 `monthSummary` 只在 `isScheduledOn(day)` 为真时计数的口径一致）；
  - “历史记录页（P7）”仍显示这条打卡（P7 按有效 `check_ins` 列出，不按计划日过滤），以保证记录不丢失、可查看与编辑日志；
  - 连续天数按当前规则只沿计划日回溯，所以该旧打卡不会被计入当前连续天数。
- 某天按新规则是计划日但历史没有打卡：正常视为漏打（连续天数中断、完成率分母增加）。
- 因为所有统计都实时由 `check_ins` + 当前习惯规则计算，不需要迁移或回填历史统计表。

## 4. 各场景如何使用同一套周期逻辑

| 场景 | 使用方式 | 涉及代码（基线路径） |
|---|---|---|
| 今日待完成/已完成列表 | `activeHabits.where((h) => h.isScheduledOn(selectedDay))`，再按 `repo.isChecked(h, selectedDay)` 分到待完成/已完成 | `lib/pages/home_page.dart` → `HabitRepository` |
| 今日进度 `done / total` | `total` = 上述计划习惯数；`done` = 其中已打卡数 | `home_page.dart` |
| 分类筛选 | 先按 `isScheduledOn(selectedDay)` 与活跃状态过滤，再按 `category_id` 过滤；计数同口径 | `home_page.dart` |
| 补卡 | 日期选择器切到过去日期后，今日页展示该日 `isScheduledOn(day)` 的习惯；非计划日不出现，因此不能通过普通 UI 在非计划日补卡；在计划日可正常打卡（走同一打卡流程） | `home_page.dart` |
| 日历格子着色/选中日详情 | 沿用 `repo.scheduledCountOn(day)` / `doneCountOn(day)` / 选中日 `activeHabits.where(isScheduledOn(day))` | `lib/pages/calendar_page.dart` |
| 月度统计 / 完成率 | `monthSummary(month, today)`：遍历当月且 ≤ 今天，对每个活跃习惯判断 `isScheduledOn(day)` 累加 scheduled；仅在这些计划日内累加已打卡 done | `lib/state/habit_repository.dart` |
| 近 14 天趋势 | `completionTrend(today)`：每天用 `scheduledCountOn/doneCountOn`；无计划日返回 null（不显示柱子） | `habit_repository.dart`、`stats_page.dart` |
| 当前连续天数 | `currentStreak(habit, today)`：从今天（今天未打卡则从昨天）向前逐日回溯；非计划日跳过；计划日未打卡即中断；下界仍为最早打卡日期（保留创建日前补卡计入的既有行为） | `habit_repository.dart` |
| 最长连续天数 | `longestStreak(habit, today)`：从习惯创建日（`created_at` 的本地日）逐日遍历到 today；非计划日不改变 run；计划日已打卡 run++，未打卡 run=0 | `habit_repository.dart` |
| 历史记录页（新增 P7） | 不只列计划日：按有效 `check_ins` 列出全部记录；用于查看被周期修改“孤立”的历史打卡 | 新增页面 |
| 编辑页周期预览 | 使用同一 `isScheduledOn` 未来 14 天预览（可选增强，非必需）；至少预览文案要与规则一致 | `habit_edit_page.dart` |

**实现要求：** `scheduledCountOn`、`doneCountOn`、`monthSummary`、`completionTrend`、`currentStreak`、`longestStreak` 必须继续统一通过 `Habit.isScheduledOn`。禁止在页面里手写 `weekdays.contains`；代码审查与测试需覆盖所有调用点。

### 4.1 连续天数细节（与现有行为对齐）

- 今天尚未打卡不算断签：`currentStreak` 从昨天开始回溯（现有行为保留）。
- 漏打一个计划日 → 连续即断；漏打非计划日（间隔天/未选星期）→ 不影响。
- 开始日期在未来 → 没有计划日，连续天数为 0；到开始日期打卡后为 1。
- 结束日期已过 → 结束后的非计划日不中断连续；但结束后不再有新的计划日，连续天数保持/按存在计划日计算（不因无计划日而增长）。
- 归档习惯不进入今日/统计（`activeHabits` 排除已归档）；恢复后连续天数按现有规则重新可见（历史打卡保留）。
- 已软删除习惯不参与任何统计。

### 4.2 日历、完成率、补卡的口径汇总

| 日期类型 | scheduled（分母） | done（分子） | 备注 |
|---|---|---|---|
| 计划日、已打卡（有效） | +1 | +1 | 补卡也计入，只要落在该习惯计划日且记录有效 |
| 计划日、未打卡 | +1 | 0 | 未来日期不计入月度/趋势（现有 `day.isAfter(today)` 截止） |
| 非计划日（即使有历史遗留打卡） | 0 | 0 | 记录保留在历史记录页与备份，不进完成率 |
| 已归档/已删除习惯 | 0 | 0 | 不进入 `activeHabits`；已归档习惯的历史打卡仍可在 P7 查看（标注“已归档”），已删除习惯不在界面显示 |
| 结束日期之后 | 0 | 0 | 不再产生计划日 |

## 5. 旧数据与 `weekdays` 兼容

1. **数据库迁移**：`ALTER TABLE habits ADD COLUMN schedule_type TEXT NOT NULL DEFAULT 'weekdays'` 等字段；旧行读取后 `schedule_type='weekdays'`，其余新字段 NULL。原有 `weekdays` 内容和现有 `isScheduledOn`（仅 `weekdays.contains`）结果完全一致。
2. **v1/v2 备份导入**：`schedule_type` 缺省按 `'weekdays'` 处理，间隔字段缺省 NULL；`weekdays` 仍按现有 `parseWeekdaysStrict` 校验（非空 1..7）。因此所有旧备份导入后行为不变。
3. **v3 备份**：写出全部新字段；校验第 1 节不变量；`schedule_type='interval'` 时 `weekdays` 仍需为非空合法 1..7（兼容占位）。
4. **v1 SharedPreferences 迁移**：`Migrator` 插入语句显式写入旧列即可；新列走 SQLite 默认值（`schedule_type='weekdays'`、其余 NULL/0/''）。不修改现有解析规则、不修改旧 key 保留策略。
5. **模型兼容**：`Habit.fromJson` / `copyWith` 为新字段提供缺省值；`scheduleLabel` 更新：
   - interval：`每隔 N 天` + 可选 ` · 至 yyyy-MM-dd`（开始日期不放在标签里，避免过长）；预览卡可用更完整文案。
   - weekdays：保持现有“每天/工作日/周末/每周一、三、五”逻辑。

## 6. 测试要点（详见 `FEATURE_001_TEST_PLAN.md` A 组）

- 每天 / 每周指定星期行为与基线一致。
- 每隔 2 天、每隔 3 天的计划日序列（含开始日、跨月、跨年、闰年 2 月）。
- 开始日期在未来：未到开始日不出现，到开始日为计划日。
- 结束日期当天包含、次日排除；结束日期早于开始日期被拒绝。
- 编辑周期：历史打卡不丢失；新计划日正确；孤立历史打卡仍保留且可在历史页查看；连续天数/完成率按新规则实时重算。
- 补卡：仅计划日可补；补卡计入完成率与连续天数；非计划日不能补卡。
- 当前/最长连续天数、月历着色、月度统计、近 14 天趋势与今日列表使用同一结果（同一习惯在多个入口的数据一致）。
- 旧习惯与 v1/v2 备份迁移后计划日与基线一致。

## 7. 未纳入与已定边界

- 每月/每年/工作日例外/暂停周期/跳过某一天/“从上次打卡起算”滚动周期：不纳入第一阶段。
- 间隔模式下 `weekdays` 占位值：保留原值，不主动改写（减少无意义写入），由校验保证其非空合法 1..7（Q4 已锁定）。
- 本地时区变化或手动改系统日期：现有应用即按本地自然日计算；本阶段不引入时区设置，跨时区场景不在测试范围（记录为已知边界）。
