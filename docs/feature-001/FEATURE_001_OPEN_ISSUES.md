# FEATURE_001_OPEN_ISSUES · 已锁定决策、风险与记录

> 任务：FEATURE-001-REV-001（只读设计修订）。本轮（最终修订）只改 `docs/feature-001/` 文档，未修改业务代码、数据库、备份格式，未构建 APK，未安装/操作手机，未提交 Git。  
> 基线：`37d2ec0`（`main`）。工作区检查结果见第 5 节。  
> 状态：Q1–Q27 已由审查方全部决定并写入各文档，作为第一阶段规格锁定；后续不再逐项讨论。

## 1. 已锁定决策（Q1–Q27）

| 编号 | 问题 | 最终决定（已锁定） | 落点文档 |
|---|---|---|---|
| Q1 | 图标是否必须原创绘制？ | 使用 Flutter Material Icons，48 个（6 类 × 8），保留全部旧 16 个；不要求原创绘制；仓库注明 Apache 2.0 许可，不复制竞品素材 | SCOPE、DATA_MODEL 6 |
| Q2 | 是否预置默认分类？ | 不预置，只有虚拟“未分类” | SCOPE、DATA_MODEL |
| Q3 | 间隔周期 N 是否允许 1？ | 不允许；N=2–365；N=1 使用“每天”模式 | SCHEDULE 2.2 |
| Q4 | 间隔模式 `weekdays` 占位值？ | 保留原值（必须为非空合法 1..7），不参与计算 | SCHEDULE 1 |
| Q5 | 结束日期适用范围？ | 仅间隔模式支持；星期模式必须为 NULL | SCHEDULE 2.4 |
| Q6 | 分类重名是否区分大小写？ | trim 后不允许重复；英文大小写不敏感（`Study` 与 `study` 视为重名） | DATA_MODEL 2.2/5、INTERACTION 10.2、BACKUP_V3 3.3 |
| Q7 | 分类筛选是否跨重启保存？ | 不保存，内存状态，默认“全部” | INTERACTION 2.1 |
| Q8 | 打卡后日志开关默认值？ | 关闭（新安装与升级均关闭） | DATA_MODEL 2.1、INTERACTION 3/11 |
| Q9 | 打卡前详情、鼓励语开关默认值？ | 均关闭 | DATA_MODEL 2.1、INTERACTION 3 |
| Q10 | 撤销后再次打卡，备注如何处理？ | 保留备注；再次打卡预填旧备注 | DATA_MODEL 2.5、INTERACTION 5 |
| Q11 | 完成时间如何记录？ | **新增 `check_ins.completed_at`**：`created_at` = 首次创建时间，`completed_at` = 最近一次有效打卡时间，`updated_at` = 最近一次数据修改时间。首次打卡 `created_at = completed_at = now`；撤销保留两个时间不清空；再次打卡只更新 `completed_at = now`，`created_at` 与记录 ID 不变；编辑日志不改 `completed_at`。v1/v2 备份导入 `completed_at = createdAtMs`；v3 备份新增 `completedAtMs`；v1→v2 迁移回填 `completed_at = created_at` | DATA_MODEL 2.3/2.5/3.2、BACKUP_V3 1/3、INTERACTION 2.3/7、TEST_PLAN A/B/D |
| Q12 | 已完成卡片点击行为？ | 打开完成详情，不直接撤销 | INTERACTION 2.3/7.1 |
| Q13 | 归档管理入口？ | 保留左滑管理（编辑/恢复/删除）及行尾/详情恢复入口 | INTERACTION 8.4 |
| Q14 | 历史记录是否允许撤销？ | 不允许，只能编辑日志 | INTERACTION 7.2、TEST_PLAN B-10 |
| Q15 | 删除习惯是否保留历史？ | 软删除；历史数据保留在数据库与备份；界面不可恢复 | DATA_MODEL 2.6 |
| Q16 | 删除确认形式？ | 两步确认，不要求输入文字 | INTERACTION 8.3 |
| Q17 | 成功音效默认值与播放时机？ | **默认关闭**（新安装与升级均关闭），用户在设置页主动开启。DB 打卡事务提交成功后**立即播放**，再弹日志弹层；日志保存/跳过、撤销、取消打卡前详情、归档、删除均不播放；设备级设置不进入备份 | SCOPE、INTERACTION 2.4/5/6/11、DATA_MODEL 2.4、BACKUP_V3 4/6、TEST_PLAN B/D |
| Q18 | 音频实现方式？ | 优先 `audioplayers`，确认依赖可构建后使用；失败则暂缓声音功能，不临时引入复杂原生方案（不采用 SoundPool/SystemSound 替代） | ESTIMATE 1/2 |
| Q19 | 静音/勿扰如何处理？ | 遵循系统媒体音量和系统行为，不自行检测或绕过 | INTERACTION 11、TEST_PLAN D-14 |
| Q20 | 是否保留独立历史记录页 P7？ | 保留 | INTERACTION 7.2 |
| Q21 | 备份方式？ | 继续文本复制粘贴，不做文件选择器 | INTERACTION 11、BACKUP_V3 |
| Q22 | 设置页归档数量口径？ | 统计未删除且已归档的习惯 | DATA_MODEL 4.5、INTERACTION 8.4 |
| Q23 | 分类习惯数口径？ | 包含已归档，不包含已软删除 | DATA_MODEL 4.5、INTERACTION 10.1、TEST_PLAN C-03 |
| Q24 | 未知备份版本测试？ | 改为拒绝 v4，并新增 v3 合法/非法用例 | BACKUP_V3 3.1、TEST_PLAN D-05 |
| Q25 | 版本号命名？ | 数据库 schema v2、备份 v3 | 全部文档 |
| Q26 | 是否提供 v2 降级导出？ | 不提供；明确提示旧版本不能导入 v3 | BACKUP_V3 2.1、INTERACTION 11 |
| Q27 | 通知与声音是否联动？ | 不联动；第一阶段不做通知触发 | DATA_MODEL、INTERACTION |

### 1.1 历史记录范围（锁定，来自审查修正）

- 历史记录（P7）：所有**未软删除**习惯（**含已归档习惯**）的有效打卡（`check_ins.deleted_at IS NULL`）。
- 今日、日历、统计：只使用未归档、未删除习惯（`activeHabits`）。
- 已删除习惯：不在应用界面显示历史，但数据仍保留在数据库与备份中。

### 1.2 周期日差定义（锁定）

- `daysBetween(start, day) = UTC(day) - UTC(start)`，正向日历日差；只用本地年月日构造 UTC 日期求天数，不把本地日期转成 UTC 时间戳比较。

## 2. 设计层面已知风险与缓解

| 风险 | 说明 | 缓解 |
|---|---|---|
| 周期规则漏接 | 若任一统计/页面仍手写 `weekdays.contains`，今日与日历/完成率不一致 | 统一 `Habit.isScheduledOn` + A-10 跨入口一致性测试 + 代码搜索审查 |
| 日期差计算错误 | 用本地 `Duration.inDays` 会在夏令时/跨时区历史日期产生 23/25 小时导致错位 | 强制按 `UTC(day) - UTC(start)` 计算正向日历日差；A-07 跨月/跨年/闰年测试 |
| 修改周期后历史“消失”误解 | 旧打卡落在非计划日后不进完成率/连续天数，但仍在历史页与备份中 | 编辑周期保存成功后 SnackBar 提示：“周期已更新；历史打卡已保留，完成率与连续天数将按新周期重新计算”（SCHEDULE 3、TEST_PLAN A-06）；P7 列出全部有效打卡 |
| 历史范围实现偏差 | 若 `allCheckInRecords()` 使用 `activeHabits`，归档习惯历史会漏掉 | 规格固定为“所有未软删除习惯（含已归档）”；B-10 断言已归档 `A` 可见、已删除 `D` 不可见 |
| 备注与 tombstone 的生命周期 | 删除习惯/撤销打卡后 note 仍在库与备份中，用户可能认为“已删除”但仍随备份导出 | 删除确认文案已说明历史保留；备份属于完整数据快照；符合现有 tombstone 语义 |
| 分类删除与备份引用 | 若漏清已归档/软删除习惯的 `category_id`，备份导出会出现悬空引用，导入被拒 | 删除分类 SQL 不带 `archived/deleted` 过滤，同事务完成；C-03 断言 4 类行全部清空；备份校验拒绝已删除分类引用 |
| 分类重名大小写 | SQLite 默认 BINARY 比较，`Study`/`study` 会同时存在 | 应用层 trim 后按小写比较；唯一索引 `COLLATE NOCASE`；备份校验同样不区分大小写；C-02 覆盖 |
| 备份 v3 校验遗漏 | 新字段组合多（mode/interval/start/end/开关与文本组合、`completedAtMs`） | 统一模型 `validate()`，保存与备份共用；D-04 逐项非法用例 |
| 旧测试受 v3 影响 | 现有测试明确断言 version 3 被拒绝 | 开发任务中显式改为拒绝 v4；不视为回归失败，不随意删除断言 |
| 滑动操作与滚动冲突 | 自写横向手势在纵向 ListView 内可能误触发或无法滚动 | 手势阈值（横向位移 > 纵向且 > 24px 才展开）；展开后滚动先收起；真机 C-06 验证；必要时改用 `Dismissible` 外露实现 |
| 音频依赖/资源 | `audioplayers` 拉取/构建可能受阻；素材版权 | Q18：确认依赖可构建后使用，失败则暂缓声音功能；资源必须自制/CC0 并记录来源；真机 D-14 |
| 数据迁移失败 | 迁移中断导致无法启动 | onUpgrade 事务回滚 + 启动错误页 + 重试；D-10/D-11；不自动清库 |
| 文本备份体积 | 新增详情/日志后 JSON 变大，复制粘贴体验下降 | 限制字段长度（500/60）；沿用现有方式；文件导入导出列为后续 |
| 激励/日志隐私 | 备份文本明文包含日志与详情 | 沿用现有纯文本本地备份定位；文档提醒用户妥善保管备份文本；不新增云同步 |

## 3. 任务书要求的边界确认

- **第一阶段不做积分**：未新增积分表/字段/备份键；第二阶段原则见 `FEATURE_001_DATA_MODEL.md` 第 8 节（独立流水 ID、撤销冲销、再打卡新流水、禁止 `UNIQUE(check_in_id)`、幂等键、同事务、备份/修复）。
- **保持每天每习惯最多一条打卡**：保留 `UNIQUE(habit_id, date)`；`completed_at` 不改记录 ID 与唯一约束。
- **打卡前详情与打卡后日志独立**：字段、开关、流程均独立。
- **左滑只显示操作**：滑动本身不改数据；删除走两步确认；归档有 SnackBar 撤销；归档保留历史并可恢复。
- **历史记录含已归档**：历史页显示已归档习惯的有效打卡；今日/日历/统计不含已归档；已删除习惯不在界面显示。
- **声音默认关闭且时机固定**：事务提交成功 → 立即播放 → 再弹日志弹层。
- **竞品资料标注**：所有借鉴均标注为 Android 应用「小习惯」Small Daily 7.1.4（`com.android.yzd.habit`），不写作官方「小日常」ShineDay；不复制素材。

## 4. 本次最终修订内容（对应审查意见）

1. 增加 `check_ins.completed_at`：数据库迁移回填、模型/DAO/Repository、备份 v3 `completedAtMs`、v1/v2 默认取 `createdAtMs`、显示口径与测试全部同步。
2. 声音默认关闭（新安装与升级均关闭）；播放时机改为“事务提交成功 → 立即播放 → 再弹日志弹层”；D-13 默认 `'0'`，D-14 覆盖立即播放/保存/跳过/撤销/取消详情/关闭开关。
3. 历史记录范围统一为“所有未软删除习惯（含已归档）”，修正 `allCheckInRecords()` 描述与 C-07、B-10 预期；已删除习惯仅保留数据不在界面显示。
4. 工作量重新划分 M0/M1/F05/F07 职责与测试归属，消除重复计算；基准合计仍为 23.8 人日（约 24 人日）。
5. 测试修正：A-04 未来日期不计入分母（分两个“今天”断言）；B-04 拆为 B-04（首次）与 B-04B（撤销后再次打卡）；导入预检摘要改为必须展示四项（版本、习惯数、打卡数、分类数）；C-02 覆盖大小写重名。
6. Q1–Q27 全部写入最终决定；图标确定使用 Material Icons，不要求原创；Q18 失败暂缓声音，不引入原生替代；Q19 遵循系统音量/静音/勿扰。

### 4.1 冻结前最终修补（本轮，对应审查第二次意见）

1. 迁移 SQL 与新建库的 `idx_categories_active_name` 统一为 `ON categories (name COLLATE NOCASE) WHERE deleted_at IS NULL`；C-02 覆盖大小写重名，D-10 同时验证索引与唯一约束行为。
2. 新建库与 v1→v2 迁移均显式写入 `sound_enabled='0'`（迁移用 `INSERT OR IGNORE`，不覆盖已有值）；读取侧保留缺失即关闭的防御逻辑；恢复备份不覆盖本机设置。
3. 备份恢复时间归一化：`created_at` 为 0 用当前时间兜底；`completed_at = max(completedAtMs 归一化值, 归一化后的 created_at)`，保证 `completed_at ≥ created_at`；新增 D-15 零时间戳恢复测试。
4. `SCHEDULE` 删除间隔模式 `weekdays` “或填全部星期”的歧义，固定为保留原值。
5. `ESTIMATE` 乐观情景不再假设“原生极简音效”，保守情景不再包含“图标原创重画”；风险项同步；基准 23.8 人日不变。
6. D-11 夹具改为“预置缺少必要列的同名 `categories` 表”，使建索引确定失败；明确断言回滚后旧表旧数据与夹具保持原样，移除夹具后重试成功。
7. 新增 C-11 旧 16 个图标码点逐个映射测试；C-03 增加界面只显示未删除 3 个习惯的断言。

### 4.2 冻结前最后小修（对应审查第三次意见，规格冻结）

1. `SCHEDULE` 第 2 节 Dart 示例改用 camelCase 字段名（`scheduleType`/`intervalDays`/`startDate`/`endDate`），与 `DATA_MODEL` 4.1 模型一致。
2. `TEST_PLAN` B-04 修正：`H1` 首次打卡 `rev=1`，保存日志后 `rev=2`；`H2` 跳过日志不改记录，`rev=1`。
3. 归档列表点击已归档行主体改为打开 P7 并按该习惯筛选（空态提示），不再打开 P6；C-08 同步。
4. 鼓励语从 P4 打卡前详情移除，统一在打卡成功反馈、已完成卡片、完成详情三处展示；SCOPE、INTERACTION、B-06 同步。
5. `SCOPE` 第 1 节改为“原有三表扩展并新增 categories，最终四张业务表”；`INTERACTION` 第 8 节标题删除 “P8”；`OPEN_ISSUES` 无空代码围栏（已核对全部文档围栏均带内容）。
6. `TEST_PLAN` 增加可控递增时钟约定（B-04B、B-08）；A-06 夹具明确 `H-int2` 的 `weekdays='1,3,5'` 占位值；B-06 增加打卡前不显示鼓励语断言。

## 5. 基线与工作区记录

- `git log -1`：`37d2ec0 DBD-FIX-001: harden backup restore and legacy migration`（与任务书基线一致）。
- `git status --porcelain`：
  - `?? docs/shineday/`（上一任务 SHINEDAY-RE-001 的说明书与截图）
  - `?? docs/shineday_review.zip`（上一任务生成的审查包）
  - `?? shineday_review.zip`（项目根目录另有一份同名 27MB ZIP，非本轮创建，来源未确认；本轮未修改、未删除）
  - `?? docs/feature-001/`（本轮 8 份设计文档，未跟踪，未提交）
  - `?? docs/feature-001_review_v3.zip`（FEATURE-001 第 3 版审查包，递进命名，规格冻结版）
  - `?? docs/feature-001_review_v3.md`、`?? feature-001_review_v3.md`（8 份文档合并副本，根目录一份用于直接复制）
- 未修改：`lib/**`、`test/**`、`android/**`、`pubspec.yaml`、`docs/db-schema.md`、`README.md`、`CHANGELOG.md`、`PROJECT_STATUS.md`。
- 未执行：`flutter build`、安装/操作手机、数据库操作、Git 提交/推送。

## 6. 与其他文档的对应

| 主题 | 关联文档 |
|---|---|
| Q2/Q3/Q4/Q5 | `FEATURE_001_SCHEDULE.md`、`FEATURE_001_BACKUP_V3.md` |
| Q6/Q7/Q8/Q9/Q10/Q11/Q15/Q22/Q23 | `FEATURE_001_DATA_MODEL.md`、`FEATURE_001_INTERACTION.md` |
| Q12/Q13/Q14/Q16/Q20 | `FEATURE_001_INTERACTION.md`、`FEATURE_001_TEST_PLAN.md` |
| Q17/Q18/Q19/Q27 | `FEATURE_001_INTERACTION.md`、`FEATURE_001_ESTIMATE.md` |
| Q24/Q25/Q26 | `FEATURE_001_BACKUP_V3.md`、`FEATURE_001_TEST_PLAN.md` |
| 里程碑与节省选项 | `FEATURE_001_ESTIMATE.md` |
