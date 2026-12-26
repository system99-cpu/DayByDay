

---

<!-- ===== FEATURE_001_SCOPE.md ===== -->

# FEATURE_001_SCOPE · 第一阶段功能范围与优先级

> 任务：FEATURE-001-REV-001（需求与技术设计修订）  
> 项目：至千里 / DayByDay  
> 代码基线：`37d2ec0`（`main`）  
> 竞品来源标注：Android 应用「小习惯」Small Daily 7.1.4，包名 `com.android.yzd.habit`。本文及同目录文档中的借鉴均来自该应用实测，与官方「小日常」ShineDay 无关；不复制其品牌、图标、音效等受版权保护素材。  
> 本文性质：设计文档。本轮不改代码、不改数据库、不构建 APK、不提交 Git。

## 1. 设计原则

1. **本地优先**：全部功能离线可用；不新增服务器、账号、云同步、会员或支付。
2. **保持简洁**：只解决“习惯记录 + 正向反馈 + 日常管理”的核心体验；不扩张到积分商城、专注计时、社交等模块。
3. **复用现有架构**：继续使用 SQLite（原有三表扩展并新增 `categories`，最终四张业务表）+ DAO + Repository 串行写队列；沿用现有 Material 3 页面与卡片风格；不新增状态管理库。
4. **数据安全优先**：保留 UUID、`rev`、`dirty`、`tombstone`、`weekdays` 非空约束、`UNIQUE(habit_id, date)`；新增字段全部可缺省；备份从 v2 升到 v3，旧备份必须可导入。
5. **同一条规则只写一次**：周期判断、完成统计、日历、连续天数、补卡共用同一个“计划日”函数。

## 2. 第一阶段范围（F01–F09）

| 编号 | 功能 | 第一阶段设计要点 | 优先级 |
|---|---|---|---|
| F01 | 图标扩充 | 统一风格图标集：6 类 × 8 个 = 48 个 Flutter 内置 Material Icons（含全部旧 16 个）；复用 `icon_code_point`，不改表结构；不复制竞品素材 | P1 |
| F02 | 习惯分类 | 新增 `categories` 表与 `habits.category_id`；分类增删改、拖动排序、今日页分类筛选；删除分类后习惯回退“未分类”；不建外键，应用层与备份层校验 | P0 |
| F03 | 自定义周期 | 保留原“每周指定星期”；新增“每隔 N 天”（N=2..365）+ 必填开始日期 + 可选结束日期；以开始日期为锚点；统一 `isScheduledOn` 判定 | P0 |
| F04 | 打卡前详情 | 习惯级开关 `precheck_enabled` + 纯文本 `precheck_content`（≤500 字）；开启时必填内容；与 F05 独立 | P0 |
| F05 | 打卡后日志 | 习惯级开关 `post_note_enabled` + `check_ins.note`（≤500 字）；打卡成功弹层填写；历史日志可查看与编辑；不启用时仍可手动查看/编辑历史日志 | P0 |
| F06 | 鼓励语 | 习惯级开关 `encouragement_enabled` + 固定文本 `encouragement_text`（≤60 字）；固定展示，不随机；独立于 F04/F05 | P1 |
| F07 | 已完成列表 | 今日页分为“待完成 / 已完成”；打卡后自动移入已完成，撤销后自动回到待完成；提供已完成详情、历史记录入口 | P0 |
| F08 | 左滑管理 | 今日页卡片与归档列表左滑只显示“编辑 / 归档 / 删除”等选项，不直接执行；归档保留历史并可恢复；删除必须二次确认并说明历史影响 | P0 |
| F09 | 成功声音 | 一条简短打卡成功音效 + 全局开关（设置页，默认关闭，由用户主动开启）；DB 打卡事务提交成功后立即播放，再弹日志弹层；可开启并持久化 | P1 |

### 2.1 不纳入第一阶段（明确排除）

- 积分 / 努力值、排行榜、心愿商店、惩罚机制（第二阶段另议，见 `FEATURE_001_DATA_MODEL.md` 第 8 节原则）。
- 同一天同一习惯多条打卡、数量型目标（次数/单位/递减）、预设增量。
- 每月 / 每年 / 工作日例外 / 节假日跳过 / 暂停周期。
- 富文本、图片、语音、视频型打卡前内容；图片/录音日志。
- 每日卡片、主题皮肤、自定义背景、仪式特效、番茄钟/专注、待办、倒数日、随记、习惯库、习惯组、日历以外的报告（周报/年报）。
- 本地通知触发、云同步、账号、家庭/组队、硬件、NFC、AI Agent、会员与充值。
- 系统级“一天的开始时间”、时区切换、修改打卡时间、补打卡多天连选、儿童锁/密码锁。

## 3. 关键交互决策（第一阶段锁定）

| 议题 | 决策 | 理由 |
|---|---|---|
| 打卡前详情与打卡后日志 | 两个独立开关，可任意组合；都不依赖对方 | 任务书要求；减少“开了详情就必须写日志”的绑定 |
| 鼓励语 | 独立开关 + 固定文本；开启时预填一条默认句，可修改；只在打卡成功反馈、已完成卡片、完成详情三处展示，打卡前不展示 | 固定文本可预测、可备份，避免随机导致用户不知道会看到什么；定位为打卡后的正向反馈 |
| 已完成列表 | 今日页内分段页签“待完成 / 已完成”（针对当前选中日期）；默认停在“待完成” | 延续现有单页结构，不新增底部 tab |
| 已完成习惯点击 | 打开“完成详情”弹层（时间、鼓励语、日志、编辑日志、历史记录、撤销打卡），不再“点一下直接取消” | 防止误撤销；满足查看历史与日志入口 |
| 待完成习惯点击 | 卡片右侧打卡按钮或卡片主体触发打卡流程（先详情后打卡） | 与现有打卡按钮一致 |
| 撤销位置 | 只在今日页/过去日期已完成卡片的完成详情中提供；需一次确认；历史记录页不允许撤销，只能编辑日志 | 防误触；与 Q14 一致；避免从历史页误改统计 |
| 左滑 | 今日页待完成/已完成卡片、归档列表支持左滑；只展开按钮，点按钮才执行 | 任务书要求；不与纵向滚动冲突 |
| 归档 | 左滑选择归档后立即执行，并显示 SnackBar（可撤销）；归档保留全部历史 | 低风险操作，提供即时撤回 |
| 删除 | 两步确认：第一步说明影响，第二步最终确认；软删除 | 任务书要求二次确认并明确历史影响 |
| 完成时间 | `check_ins.completed_at` 记录最近一次有效打卡时间：首次打卡 `completed_at = created_at = now`；撤销保留两个时间；再次打卡只把 `completed_at` 更新为 now，`created_at` 不变 | 再次打卡后完成时间准确；不改记录 ID 与每日唯一约束 |
| 声音默认值 | 新安装与升级后默认 **关闭**；用户在设置页主动开启；只在打卡成功时播放，且在 DB 打卡事务提交成功后立即播放、再弹日志弹层；撤销、日志保存/跳过、取消打卡前详情均不播放 | 声音是主动反馈，未经用户选择不自动播放；不随备份迁移，属于设备设置 |
| 周期 N 范围 | 整数 2–365；N=1 请直接使用“每天” | 避免与“每天”重复语义；上限覆盖一年一次 |
| 分类默认数据 | 不预置分类，只有虚拟“未分类” | 避免替用户造数据；旧习惯迁移后自然归入“未分类” |
| 删除习惯 | 保持软删除（tombstone）：界面与统计不再出现，打卡记录仍保存在本机数据库与备份中；界面不可恢复 | 与现有同步预留语义一致，不破坏历史备份 |

## 4. 验收标准（第一阶段完成的定义）

### 4.1 功能验收

- F01：新建/编辑页显示 6 个分类共 48 个图标；旧习惯原图标仍正确显示、仍可选；不新增数据库字段。
- F02：可创建、改名、拖动排序、删除分类；今日页可按“全部/未分类/分类”筛选；删除分类后无孤儿习惯；已归档/已删除习惯的 `category_id` 也在同一事务清空。
- F03：可配置每隔 N 天 + 开始日期（必填）+ 结束日期（可选）；今日待完成、补卡日期列表、日历着色、月度统计、完成率、当前/最长连续天数全部使用同一计划日逻辑；修改周期不删历史打卡。
- F04：开启后，点击习惯先出现要求页；关闭后直接进入打卡；开启但内容为空时保存被阻止。
- F05：开启后，打卡成功出现日志弹层，保存/跳过均可；关闭后不弹；已完成详情与历史记录里仍可查看和编辑已有日志；撤销后再打卡时备注保留并预填；撤销后再次打卡复用同一记录，`created_at` 不变，`completed_at` 更新为再次打卡时间；完成详情、已完成卡片、历史记录均显示 `completed_at`。
- F06：开启后，鼓励语显示在打卡成功反馈（SnackBar/弹层）、已完成卡片、完成详情三处；打卡前详情页不显示；关闭后不显示；同一习惯始终显示同一句。
- F07：打卡成功后习惯立即出现在“已完成”，不再在“待完成”；撤销后立即回到“待完成”；日期切换可查看过去日期的已完成列表；历史记录页可看到所有未软删除习惯（含已归档习惯）的全部有效打卡及日志；已删除习惯的记录不在界面显示（数据仍保留在数据库与备份中）。
- F08：左滑只展开按钮；编辑、归档、删除均可达；删除需两步确认且文案明确“不再显示，历史打卡保留在本机且界面不可恢复”；归档后可在设置页“已归档习惯”恢复。
- F09：默认关闭；开启后打卡事务提交成功立即播放一次短音效（在日志弹层出现之前）；日志保存/跳过、撤销、取消打卡前详情、归档、删除均不播放；关闭开关后不播放；重启应用开关状态保留。

### 4.2 数据与兼容验收

- 现有 v1 数据库可自动迁移到 v2（详细字段见 `FEATURE_001_DATA_MODEL.md`）；迁移失败时原库回滚到 v1，应用启动显示错误页，不丢数据。
- 现有 v1、v2 备份仍可导入，旧习惯行为与迁移前完全一致；v1/v2 打卡导入后 `completed_at = createdAtMs`；v3 导出/导入往返一致（含 tombstone、已归档、分类、日志、`completedAtMs`）。
- 非法备份（未知版本、非法分类引用、孤儿打卡、重复 id、非法日期、非法周期参数、超长文本）在写库前被拒绝，现有数据与缓存不变。
- 空备份保护扩展到三张业务表；恢复失败事务回滚。
- 现有 6 个单元测试/回归测试中，只有“拒绝未知版本 3”这一条 v2 时代断言需随 v3 上线改为“拒绝 v4”；其余必须继续通过（见 `FEATURE_001_TEST_PLAN.md`）。

## 5. 需求来源对照

| 任务书要求 | 对应文档 |
|---|---|
| 任务 1 范围与交互要求 | 本文 + `FEATURE_001_INTERACTION.md` |
| 任务 2 自定义周期 | `FEATURE_001_SCHEDULE.md` |
| 任务 3 打卡前详情、日志、鼓励语 | `FEATURE_001_DATA_MODEL.md` 第 3 节 + `FEATURE_001_INTERACTION.md` 第 4–6 节 |
| 任务 4 积分暂缓与原则 | `FEATURE_001_DATA_MODEL.md` 第 8 节 |
| 任务 5 数据库设计 | `FEATURE_001_DATA_MODEL.md` |
| 任务 6 备份 v3 | `FEATURE_001_BACKUP_V3.md` |
| 任务 7 界面与交互 | `FEATURE_001_INTERACTION.md` |
| 测试与验收设计 | `FEATURE_001_TEST_PLAN.md` |
| 工作量估算 | `FEATURE_001_ESTIMATE.md` |
| 已锁定决策（Q1–Q27）与风险 | `FEATURE_001_OPEN_ISSUES.md` |

## 6. 竞品借鉴边界

- 借鉴：分类筛选与排序、列表左滑管理、打卡前详情独立开关、打卡后日志独立开关、习惯级鼓励语、完成/待完成分区、归档恢复、成功音效开关。
- 不借鉴：VIP 会员墙、积分商城/排名/惩罚、电话/短信提醒与点数充值、每日卡片、仪式粒子、主题皮肤、专注、社交、云同步、多天批量补卡、数量型打卡。
- 素材：图标使用项目自有图标集（第一阶段由 Flutter 内置 Material Icons 字形整理而成，Apache 2.0 许可）；成功音效必须使用自制或 CC0/可商用免费素材，并在仓库记录来源；不得使用小习惯的图标文件、音效文件或界面截图。


---

<!-- ===== FEATURE_001_INTERACTION.md ===== -->

# FEATURE_001_INTERACTION · 页面结构与交互流程

> 基线：DayByDay `37d2ec0`，现有 4 个底部页：今日 / 日历 / 统计 / 设置。  
> 设计原则：沿用现有页面与视觉（Material 3、白色圆角卡片、主题色 `#6C8CFF`）；只增加必要页面/弹层；不新增底部导航项。  
> 竞品来源：Android 应用「小习惯」Small Daily 7.1.4（`com.android.yzd.habit`），只借鉴交互逻辑。

## 1. 页面/弹层清单

| 编号 | 页面/弹层 | 类型 | 入口 | 状态 |
|---|---|---|---|---|
| P1 | 今日页（待完成 / 已完成） | 现有页面改造 | 底部“今日” | 修改 |
| P2 | 习惯编辑页 | 现有页面改造 | 新建按钮 / 左滑“编辑” / 长按“编辑” / 完成详情“编辑习惯” | 修改 |
| P3 | 图标选择弹层 | 新增底部弹层 | 习惯编辑页 → 图标 | 新增 |
| P4 | 打卡前详情页 | 新增全屏页 | 点击开启“打卡前详情”的待完成习惯 | 新增 |
| P5 | 打卡成功与日志弹层 | 新增底部弹层 | 打卡成功后（`post_note_enabled=true`） | 新增 |
| P6 | 完成详情弹层 | 新增底部弹层 | 点击已完成习惯 / 历史记录条目（只读模式） | 新增 |
| P7 | 历史记录页 | 新增页面 | 已完成页签“历史记录” / 完成详情“历史记录” / 习惯编辑页“历史打卡” | 新增 |
| P8 | 分类管理页 | 新增页面 | 设置 → 习惯分类 | 新增 |
| P9 | 分类编辑弹窗 | 新增对话框 | 分类管理 → 新建/编辑 | 新增 |
| P10 | 设置页（新增分类/声音/归档滑动） | 现有页面改造 | 底部“设置” | 修改 |
| P11 | 归档列表（设置页内） | 现有区块改造 | 设置 → 已归档习惯 | 修改 |
| P12 | 删除习惯二次确认弹窗 | 新增对话框（两步） | 左滑/长按“删除”、编辑页删除按钮 | 新增 |

不改页面：日历页、统计页的视觉不变，仅其数据源改为统一周期判定（见 `FEATURE_001_SCHEDULE.md`）。

## 2. 今日页（P1）

### 2.1 结构

```text
┌─────────────────────────────────────┐
│ 今天 · 12月21日 周一                 │  ← 点击仍打开现有日期选择器（补卡）
│ 已完成 3 / 8                         │
│ ▓▓▓▓▓▓░░░░░░░░░░░░                   │
├─────────────────────────────────────┤
│ [全部] [未分类] [健康] [学习] ...     │  ← 分类筛选横向 chips（新增）
├─────────────────────────────────────┤
│ 待完成 5      |      已完成 3         │  ← 分段页签（新增），默认“待完成”
├─────────────────────────────────────┤
│ [图标] 早起           [○ 打卡按钮]    │  ← 卡片左滑展开操作
│ [图标] 阅读                          │
│ ...                                  │
└─────────────────────────────────────┘
              [＋ 新习惯]（现有 FAB）
```

- 顶部日期标题、进度条、FAB 保持现有行为。
- 分类筛选：横向滚动 chips。“全部”始终第一；“未分类”第二（固定存在）；其后是按 `sort_order` 排列的未删除分类。筛选状态保存在页面内存中（切换底部 tab 保留，重启应用重置为“全部”）；不写入数据库。
- 分段页签：`待完成 (n)` / `已完成 (m)`。`n + m` 等于当前选中日期、当前分类筛选下应打卡的活跃习惯数。
- 列表排序：同一分组内按 `created_at` 升序（沿用现有顺序）。左滑/长按不改变顺序。
- 已完成页签右上角提供文字按钮“历史记录”（打开 P7，默认当前习惯不指定时的全部历史列表；见第 7 节）。

### 2.2 待完成卡片

- 点击行为：
  1. 若习惯 `precheck_enabled = true` → 打开 P4 打卡前详情页。
  2. 否则直接进入打卡执行（第 5 节）。
- 点击卡片主体或右侧圆形打卡按钮都触发同一流程；同一时刻只允许一个打卡流程（一个 `_checkingIn` 标记，流程结束/弹层关闭前忽略重复点击）。
- 左滑 → 依次露出 编辑 / 归档 / 删除（第 8 节）。
- 长按 → 仍打开底部操作菜单（编辑 / 归档 / 删除），删除走同一两步确认；作为手势的可发现性补充。

### 2.3 已完成卡片

- 显示：图标、名称、鼓励语（仅当 `encouragement_enabled = true` 时显示在名称下一行，截断 1 行）、完成时间 `HH:mm`（取 `check_ins.completed_at`，即最近一次有效打卡时间）、绿色/主题色对勾；不再有右侧打卡按钮。
- 点击 → 打开 P6 完成详情弹层。
- 左滑 → 编辑 / 归档 / 删除（与待完成相同）。
- 长按 → 底部操作菜单（编辑 / 归档 / 删除）。

### 2.4 状态与提示

| 事件 | 行为 |
|---|---|
| 打卡成功且开启日志 | 提交打卡事务 → 成功后立即播放成功音效（若开启）→ 再弹 P5；保存/跳过后关闭弹层；习惯从待完成消失、出现在已完成；SnackBar“已完成，已移入已完成列表”，附“查看”按钮（切到已完成页签） |
| 打卡成功且未开启日志 | 提交打卡事务 → 成功后立即播放成功音效（若开启）；SnackBar 显示“打卡成功”+ 鼓励语（若开启）；习惯移入已完成；不自动切页签 |
| 撤销打卡 | 在 P6 确认后：记录软删除（保留 `created_at` 与 `completed_at`），不播放音效；关闭弹层，若当前在已完成页签则该习惯回到待完成；SnackBar“已撤销，已回到待完成”，附“查看”按钮（切到待完成页签） |
| 待完成清空 | 空态“今天的习惯都完成了”+ 按钮“查看已完成” |
| 已完成清空 | 空态“这一天还没有完成的习惯” |
| 当日无应打卡习惯 | 沿用现有可能为空态“今天还没有安排习惯”；若全被筛选掉，则显示“该分类下没有今日习惯”，提供“查看全部” |
| 日期切换到过去 | 待完成/已完成按所选日期的打卡状态计算；可补卡（第 5 节）；日期为未来时允许查看，但打卡按钮禁用并提示“未来日期不能打卡” |

## 3. 习惯编辑页（P2）

保留现有“预览卡 + 字段 + 保存按钮”和编辑页右上角删除图标。字段顺序与内容调整如下：

1. 预览卡（显示名称、图标、颜色、周期标签）。
2. 习惯名称（必填，≤20 字，沿用）。
3. **分类**（新增）：下拉/底部选择，选项为“未分类”+ 未删除分类；旁边“管理分类”入口跳 P8。默认新建为“未分类”，编辑时为当前分类（若分类已删除则显示“未分类”）。
4. 图标：当前图标 + “更换图标”按钮 → 打开 P3。
5. 颜色：现有 8 色。
6. 频率：
   - 分段选择：`按星期` / `每隔 N 天`。
   - 按星期：现有 7 个星期圆点 + 快捷“每天 / 工作日 / 周末”；至少选一天。
   - 每隔 N 天：
     - 数字输入框 `每隔 [ 2 ] 天`（整数 2–365），可配 `+ / -` 步进；
     - 开始日期行 `开始日期：2026-12-21`（必填；新建切换到该模式时默认今天，可改到过去或未来）；
     - 结束日期行 `结束日期：不设置`（可选；点击选择日期；已设置时右侧有清除按钮；不得早于开始日期）；
     - 预览文案：“从 2026-12-21 起，每 2 天一次；不设结束日期”。
7. 提醒（沿用，仍仅保存不触发通知）。
8. **打卡前详情**（新增）：
   - 开关 `打卡前显示详情`（默认关）；
   - 开关打开后出现多行输入框 `详情内容`（必填，≤500 字，3–6 行自适应），提示“打卡前会先展示这段内容，确认后再完成打卡”；
   - 关闭开关时已输入内容保留在内存/数据库，不清空。
9. **打卡后日志**（新增）：开关 `打卡完成后填写日志`（默认关），副标题“打卡成功后会弹出日志输入框，可跳过”。
10. **鼓励语**（新增）：
    - 开关 `显示鼓励语`（默认关）；
    - 打开后出现单行输入框（≤60 字），新建时预填默认句 `每天一小步，也是在前进。`，可修改；必填（去空格后不能为空）。
11. 备注（沿用，≤100 字）。
12. 保存按钮；编辑页右上角删除按钮（走两步确认）。

保存校验（按顺序）：名称非空 → 星期模式至少一天 / 间隔模式 N 为 2–365 且开始日期合法、结束日期为空或不早于开始日期 → 若开启打卡前详情则内容非空 → 若开启鼓励语则文本非空 → 分类若指向已不存在分类则置为未分类。校验失败用 SnackBar 提示并把焦点留在对应字段附近。

## 4. 打卡前详情页（P4）

全屏页，AppBar 标题“打卡前”，右上角无保存按钮。

```text
┌─────────────────────────────────────┐
│ ← 打卡前                             │
│  [图标]  早起                         │
│  12月21日 周一                       │
│                                       │
│  详情内容（precheck_content 原文，     │
│  自动换行、可滚动）                    │
│                                       │
│  [      完成打卡      ]               │
│  [       取消        ]               │
└─────────────────────────────────────┘
```

- 页面在打卡前只读展示，不提供编辑入口（编辑在习惯编辑页）；不显示鼓励语（鼓励语只在打卡成功反馈、已完成卡片、完成详情三处展示）。
- “完成打卡”→ 执行打卡（第 5 节）；“取消”或返回键 → 不产生打卡、不播声音、不弹日志。
- 开启打卡前详情但内容为空的情况在保存时已被阻止；若历史备份数据导致为空，则显示占位“完成下面的打卡”，不崩溃。

## 5. 打卡执行流程（统一状态机）

```mermaid
flowchart TD
  A[用户点击待完成习惯] --> B{precheck_enabled?}
  B -- 是 --> C[打开 P4 打卡前详情]
  C -- 取消/返回 --> Z[无变化]
  C -- 完成打卡 --> D[执行打卡事务]
  B -- 否 --> D
  D --> E{成功?}
  E -- 否 --> F[SnackBar 打卡失败，无声音]
  E -- 是 --> G[状态更新：移入已完成]
  G --> S[立即播放成功音效（若开启）]
  S --> H{post_note_enabled?}
  H -- 是 --> I[打开 P5 日志弹层]
  I -- 保存 --> J[更新 note 字段，不播声音]
  I -- 跳过/返回 --> K[不改 note，不播声音]
  J --> M[SnackBar 提示]
  K --> M
  H -- 否 --> M
```

- **执行打卡事务**（DAO）：插入新记录（`note=''`、`created_at=now`、`completed_at=now`）或复活已软删除的同日记录（`deleted_at=NULL`、`completed_at=now`，保留原 `note` 与原 `created_at`，见数据模型）；若已存在有效记录则视为幂等，不重复插入（防止连点）。
- **成功后顺序（固定）**：① 打卡事务成功提交；② 若音效开关开启，立即播放一次成功音效；③ 若 `post_note_enabled=true`，再弹出 P5 日志弹层。日志未填不应延迟成功声音。
- **幂等/防抖**：Repository 串行队列 + UI `_checkingIn` 标志；连续点击只处理一次。若记录已有效存在，不弹第二次日志弹层、不播声音，仅提示“今日已打卡”。
- **日志弹层默认值**：新建打卡为空；撤销后再次打卡显示原 `note` 文本（取自复活后记录保留的 `note`，预填，可改可清空）。
- **完成时间**：卡片、完成详情、历史记录显示 `completed_at`；编辑日志不改 `completed_at`，只改 `note/updated_at`。
- **补卡**：切换到过去日期后点击习惯，走同一流程；弹层标题区显示所选日期而不是“今天”；对过去日期同样适用 precheck/日志/声音规则（成功音效在日志弹层出现前播放一次）。
- **未来日期**：打卡按钮禁用。
- **重复打卡**：第一阶段沿用 `UNIQUE(habit_id, date)`，同一习惯同一天只有一条记录；已完成卡片不再提供直接打卡按钮。

## 6. 打卡成功与日志弹层（P5）

底部弹层（`showModalBottomSheet`，`isDismissible: false`，可下滑返回但视同“跳过”）：

```text
┌─────────────────────────────────────┐
│  ✓ 打卡成功                12月21日  │
│  [图标] 早起 · 周一                  │
│  鼓励语（若开启）：每天一小步……       │
│                                       │
│  ┌───────────────────────────────┐   │
│  │ 写点此刻的感受……（可选）        │   │
│  │ 多行输入，最多 500 字           │   │
│  └───────────────────────────────┘   │
│  0 / 500                             │
│  [ 跳过 ]          [ 保存 ]          │
└─────────────────────────────────────┘
```

- 标题“打卡成功”；显示习惯、日期、鼓励语（开启时）。
- 成功音效已在打开本弹层之前播放；在本弹层保存、跳过或关闭都不再播放声音。
- 输入框多行（2–5 行自适应），`maxLength: 500`，显示计数；可选。
- “保存”：把输入内容写入 `check_ins.note`（允许为空字符串，表示清空/不留日志），更新 `rev/updated_at/dirty`，关闭弹层。
- “跳过”、下滑或系统返回键：不修改 `note`（新打卡保持空；再次打卡保持原备注），关闭弹层。
- 弹层打开期间，后台状态已是“已完成”，即使进程被系统杀死也不会丢失打卡记录。
- 不提供图片/语音/模板/心情标签。

## 7. 完成详情（P6）与历史记录（P7）

### 7.1 完成详情弹层（P6）

- 入口：点击已完成卡片；或在 P7 点击某条记录（只读模式，不显示撤销）。
- 内容：
  - 习惯图标、名称、所属日期、完成时间（`check_ins.completed_at` 本地 `HH:mm`，即最近一次有效打卡时间；跨日/补卡显示完整日期时间）；
  - 鼓励语（仅当习惯当前开启鼓励语；固定文本）；
  - “打卡日志”：显示 `note`；无日志时显示“还没有日志”。右侧按钮“编辑日志”→ 弹出单字段编辑弹层（多行，≤500 字，保存/取消），保存即写库；**不受 `post_note_enabled` 开关限制**（关闭开关后仍可手动编辑历史日志）；
  - 按钮“历史记录”→ 打开 P7；
  - 按钮“撤销打卡”（红色文字，仅从今日/过去日期的已完成卡片进入时显示）→ 确认对话框：“撤销 12月21日 的打卡？撤销后该习惯会回到待完成列表。已填写的日志会保留。” [取消 / 撤销] → 确认后 DAO 软删除该记录；关闭 P6；SnackBar 提示；若在已完成页签，自动切到待完成页签并定位无需滚动（可选高亮该卡片 1 秒）。
- 完成详情不允许修改完成时间、不允许删除历史日志（只能清空内容）。

### 7.2 历史记录页（P7）

- 入口：
  - 已完成页签顶部“历史记录”→ 显示所有未软删除习惯（含已归档习惯）的有效打卡记录（按日期倒序，同日按习惯 `created_at` 升序）；
  - 完成详情“历史记录”或习惯编辑页“历史打卡”→ 只显示该习惯的记录；
- 列表行：日期（如 `12月21日 周一`）、习惯名/图标、完成时间（`completed_at`）、日志摘要（第一行，最多 1 行；无日志显示“无日志”）；已归档习惯的历史记录也可见（标注“已归档”）；已删除习惯（tombstone）不显示。
- 历史范围（锁定）：历史记录 = 所有未软删除习惯（含已归档）的有效打卡（`check_ins.deleted_at IS NULL`）；今日、日历、统计只使用未归档且未删除习惯；已删除习惯不在界面显示历史，但数据仍保留在数据库与备份中。
- 点击行 → 打开 P6：对当天仍属“该习惯应打卡日且未在今天的”历史记录，不显示撤销按钮？为简化并满足“补卡/历史管理”，**历史记录页中的记录**点击后只提供“编辑日志”，不提供撤销（撤销只在今日页/过去日期已完成列表的 P6 中提供，避免从历史页误改统计）。该规则写入测试。
- 空态：“还没有打卡记录”。

## 8. 手势与左滑管理

### 8.1 左滑操作

- 适用：今日页待完成卡片、已完成卡片、设置页归档列表行。
- 实现：自写轻量 `SwipeActionTile`（横向拖动手势 + 固定宽度操作区），不引入第三方滑动库；一次只允许一行展开；点击其他区域或纵向滚动时收起；操作区最大宽度约 3 个按钮。
- 露出按钮（从左到右）：
  - 今日页卡片：`编辑` / `归档` / `删除`；
  - 归档列表行：`编辑` / `恢复` / `删除`；
- 只露出按钮，**滑动本身不触发任何数据修改**；点击按钮才执行。
- 红/橙/主色分别用于删除/归档/编辑（沿用现有配色）。

### 8.2 归档

- 点击“归档”→ 直接执行 `archiveHabit(id, true)`；习惯从今日页（待完成与已完成）与统计/日历的活跃集合移除；打卡记录保留，并在历史记录页（P7）继续可见（标注“已归档”）。SnackBar：“已归档「名称」，可在 设置 → 已归档习惯 中恢复”，附“撤销”按钮（4 秒内可点，调用 `archiveHabit(id, false)`）。
- 归档操作不需要弹窗确认；已归档习惯保留原分类（分类删除时其 `category_id` 也会清空）。

### 8.3 删除（两步确认）

- 第一步对话框：
  - 标题：“删除「名称」？”
  - 内容：“删除后，该习惯及其打卡记录将不再显示在今日、日历和统计中。历史打卡数据仍保留在本机备份里，但无法在应用内恢复。建议优先选择归档。”
  - 按钮：`取消` / `继续删除`
- 第二步对话框（第一步点“继续删除”后）：
  - 标题：“再次确认删除”
  - 内容：“此操作不可在界面撤销。确定删除「名称」？”
  - 按钮：`返回` / `确认删除`（错误色）
- 确认后调用 `deleteHabit(id)`（软删除 `habits.deleted_at=now`，`rev+1`，`dirty=1`，`updated_at=now`）；打卡记录不物理删除、不修改。返回列表并 SnackBar“已删除”。若当前在 P6/P7，先关闭弹层/返回列表。
- 取消任一步均不修改数据。

### 8.4 归档列表（P11）

- 设置页现有“已归档习惯（N）”区块保留，行内提供图标、名称、分类/频率标签；行尾保留“恢复”按钮，同时支持左滑 `编辑` / `恢复` / `删除`。
- 点击已归档行主体 → 打开 P7 历史记录页并按该习惯筛选（无历史记录时显示空态）；不打开 P6（归档行代表习惯，不带某一天的打卡记录）。恢复按钮与左滑 `编辑` / `恢复` / `删除` 保持不变。
- “恢复”后回到今日页（若当天应打卡则出现在待完成/已完成对应页签；若当天不应打卡则只在未来应打卡日出现）；SnackBar“已恢复”。

## 9. 图标选择弹层（P3）

- 底部弹层，高度约 65% 屏；顶部标题“选择图标”，右上角关闭。
- 结构：6 个分类页签横向滚动（健康饮食 / 运动放松 / 学习成长 / 工作理财 / 生活日常 / 兴趣情绪）；下方 6 列网格展示 8 个图标（每类 8 个，共 48 个，清单见 `FEATURE_001_SCOPE.md` 或数据模型文档第 7 节）。
- 当前选中图标高亮；底部实时预览当前颜色下的图标效果。
- 点击图标 → 关闭弹层并选中；无搜索、无 emoji、无自定义上传、无颜色选择（颜色仍在编辑页 8 色中选）。
- 新建页与编辑页共用该弹层；原 16 个图标全部包含在 48 个之中，旧习惯可直接高亮选中。

## 10. 分类管理（P8/P9）

### 10.1 分类管理页

- 入口：设置 → “习惯分类”；习惯编辑页 → 分类行右侧“管理分类”。
- AppBar：“习惯分类”；提示条：“拖动右侧把手调整顺序；删除分类不会删除习惯，习惯会回到「未分类」。”
- 列表：`ReorderableListView`（Flutter 内置，长按拖动把手或直接长按行拖动）；每行显示：拖动把手、分类名、`N 个习惯`（统计全部未删除习惯，含已归档；不含已软删除习惯；避免用户误以为归档习惯丢失分类）、编辑图标、删除图标。
- 空态：“还没有分类。新建分类后，可以在今日页按分类筛选习惯。”；底部/浮动按钮“新建分类”。
- 拖动结束立即写库（单事务更新受影响行的 `sort_order`、`rev+1`、`dirty=1`、`updated_at`）；写入失败回滚并恢复原顺序、SnackBar 提示。
- 排序编号：保存为 0,1,2…（间隙无要求）；新建分类 `sort_order = max(active)+1`（空则为 0）。

### 10.2 新建/编辑分类弹窗（P9）

- 标题：“新建分类” / “编辑分类”；单行输入框，占比默认空，≤20 字（去首尾空格）；取消 / 保存。
- 校验：不能为空；不能与未删除分类重名（去首尾空格后比较，英文大小写不敏感，如“Study”与“study”视为重名）；错误在输入框下提示，不关闭弹窗。
- 保存：新建插入新 UUID，`rev=1,dirty=1`；编辑更新名称，`rev+1,dirty=1`。

### 10.3 删除分类

- 对话框：“删除分类「学习」？该分类下的 3 个习惯将回到「未分类」，打卡记录不受影响。” [取消 / 删除]
- 确认后在同一个事务内：
  1. 将所有 `habits.category_id = 目标 id` 的行（包括已归档与已软删除习惯）置 `category_id = NULL`、`rev+1`、`dirty=1`、`updated_at=now`（保证无孤儿引用，备份校验通过）；
  2. 对分类行置 `deleted_at=now`、`rev+1`、`dirty=1`、`updated_at=now`。
- 失败整体回滚，SnackBar 提示。

## 11. 设置页（P10）

保留现有“数据备份 / 已归档习惯 / 关于”结构，新增：

1. 在“数据备份”之前新增分组“习惯”：
   - `习惯分类`（ListTile，进入 P8）；
   - `打卡成功音效`（SwitchListTile，默认关；副标题“开启后，打卡成功时播放一段短提示音”；立即写入 `meta.sound_enabled`；新安装与升级后均为关闭，由用户主动开启）。
2. “数据备份”导出弹窗文案更新：标题“导出备份”；说明增加“备份格式 v3（包含分类、打卡日志、周期设置）。旧版本应用无法导入 v3 备份。”；仍复制 JSON 文本。
3. 导入弹窗：说明增加“支持 v1 / v2 / v3 备份；导入前会先校验”。预检对话框**必须展示**摘要：版本、习惯数、打卡数、分类数（四项缺一不可，见 `FEATURE_001_TEST_PLAN.md` D-12）；校验失败或空备份的提示不得退化。
4. 归档区块：行支持左滑（第 8.4 节）。
5. “关于”行可选增加“备份格式 v3 · 数据库 schema v2”（便于支持排查；非必须）。

## 12. 错误与边界提示（交互层）

| 场景 | 提示/行为 |
|---|---|
| 保存习惯时校验失败 | SnackBar 具体原因；不关闭页面 |
| 分类重名/空名 | 弹窗内联错误；不写库 |
| 分类拖动保存失败 | 恢复原顺序 + SnackBar |
| 打卡写入失败 | SnackBar“打卡失败，请重试”；不播放音效；卡片保持待完成 |
| 日志保存失败 | 保留弹层与已输入文本，SnackBar“保存失败，请重试” |
| 导入备份格式错误 | 现有 SnackBar“导入失败：备份文本格式不正确”；具体原因（如“非法分类引用”）记入日志/可展开详情（可选） |
| 导入 v3 到旧版 | 旧版提示格式不支持；新版导出弹窗已提前告知不可降级 |
| 归档撤销 SnackBar 超时 | 不再可撤销；可到设置页恢复 |
| 数据迁移失败 | 启动错误页：“数据升级失败，原数据未改动。请重试或联系支持。”附“重试”按钮（重新打开数据库）；不进入主界面 |


---

<!-- ===== FEATURE_001_SCHEDULE.md ===== -->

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


---

<!-- ===== FEATURE_001_DATA_MODEL.md ===== -->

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
| 健康饮食 | favorite, monitor_heart, bedtime, water_drop, fastfood, local_drink, medication, restaurant |
| 运动放松 | directions_run, fitness_center, directions_bike, pool, sports_basketball, self_improvement, spa, hiking |
| 学习成长 | menu_book, school, edit_note, translate, calculate, science, history_edu, psychology |
| 工作理财 | work_outline, laptop, code, schedule, checklist, lightbulb, task_alt, savings |
| 生活日常 | cleaning_services, laundry, shopping_cart, home, pets, local_florist, phone_iphone, payments |
| 兴趣情绪 | flag, star, sentiment_satisfied, emoji_events, music_note, brush, camera_alt, local_fire_department |

- 存储不变：仍是 `icon_code_point = icon.codePoint`；旧习惯码点必定命中集合。旧 16 个码点需逐个映射验证（见测试计划 C-11），不能只验证图标数量为 48。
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


---

<!-- ===== FEATURE_001_BACKUP_V3.md ===== -->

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
| v3 打卡（`note` / `completedAtMs` 缺失） | `note = ''`；`completedAtMs` 缺失或 null 时取 `createdAtMs`；出现但非整数或小于 `createdAtMs` 则拒绝 |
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
| `completedAtMs` | 缺失/null → 取 `createdAtMs`；存在必须为 int 且 ≥ `createdAtMs`（毫秒时间戳；小于 `createdAtMs` 或非整数 → 拒绝） |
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


---

<!-- ===== FEATURE_001_TEST_PLAN.md ===== -->

# FEATURE_001_TEST_PLAN · 测试与验收清单

> 基线：DayByDay `37d2ec0`。测试环境建议：单元/集成用 `flutter test`（`sqflite_common_ffi` 临时库，沿用 `test/test_utils.dart`）；UI 交互可用 widget test；声音与真实手势必须真机（或 Android 模拟器，需注明）验证。  
> 既有测试文件：`test/backup_restore_test.dart`、`test/backup_restore_batch2_test.dart`、`test/migration_test.dart`、`test/widget_test.dart` 等。开发阶段新增测试建议放：`test/schedule_test.dart`、`test/category_test.dart`、`test/checkin_flow_test.dart`、`test/backup_v3_test.dart`、`test/db_migration_v2_test.dart`。  
> 真机列：**是**=必须真机；**可选**=有设备时走查；**否**=单元/内存库或 widget test 足够。

## 1. 测试数据约定

- 固定“今天”通过参数注入（`now`/`today`）或在临时库测试中显式调用日期参数；UI widget test 若依赖 `DateTime.now()`，用可在测试中构造的日期（如 2026-12-21，周一）或仅验证与日期无关的分支。
- 可控时钟：涉及 `completed_at`/`updated_at` 严格递增的测试（B-04B、B-08 等）必须注入可控时钟（递增时钟，每次取时间 +1ms 或 +1s），不得依赖真实时钟，避免同一毫秒执行导致偶发失败。
- 标准习惯样例：
  - `H-daily`：`weekdays='1,2,3,4,5,6,7'`，`schedule_type='weekdays'`。
  - `H-mwf`：`weekdays='1,3,5'`，`schedule_type='weekdays'`。
  - `H-int2`：`schedule_type='interval'`, `interval_days=2`, `start_date='2026-12-21'`（周一）；`weekdays='1,3,5'`（间隔模式保留的原值占位，A-06 切回星期模式时恢复为此值）。
  - `H-int3`：`interval_days=3`, `start_date='2026-12-31'`。
  - `H-future`：`interval_days=2`, `start_date='2027-01-05'`。
- 破坏性数据操作只在临时测试库或测试专用账号进行；开发阶段真机测试不得使用用户已有真实数据的正式库（先导出备份，或使用 debug 包测试库；当前不授权安装/操作手机）。

## 2. A 组：周期与统一计算逻辑

| ID | 测试前提 | 操作步骤 | 预期结果 | 数据库验证点 | 真机 |
|---|---|---|---|---|---|
| A-01 | 空库，创建 `H-daily`（每天） | 1) 新建习惯，频率选“每天”保存；2) 取 2026-12-21（周一）～2026-12-27 逐日调用 `isScheduledOn`；3) 查看今日列表、月历、统计 | 7 天全部为计划日；今日出现；月历每日有应打卡；周标签“每天”；行为与基线一致 | `habits.schedule_type='weekdays'`、`interval_days/start_date/end_date` 均为 NULL、`weekdays='1,2,3,4,5,6,7'` | 否 |
| A-02 | 空库，创建 `H-mwf`（周一、三、五） | 1) 频率按星期选一/三/五保存；2) 检查 2026-12-21～27 计划日；3) 12-22（周二）切到该日查看今日页；4) 统计/连续天数 | 仅 12-21、12-23、12-25 为计划日；周二今日页不出现该习惯；连续天数跳过非计划日；标签“每周一、三、五” | `weekdays='1,3,5'`；新字段为默认值 | 否 |
| A-03 | 空库，创建 `H-int2`（每 2 天，开始 2026-12-21） | 1) 新建选“每隔 2 天”，开始日期 2026-12-21，保存；2) 检查 12-15～12-30 计划日；3) 查看今日待完成 | 12-20 及以前 false；12-21、23、25、27、29 为 true；12-22、24 等 false；今日（12-21）出现一次；标签“每隔 2 天” | `schedule_type='interval'`、`interval_days=2`、`start_date='2026-12-21'`、`end_date=NULL`、`weekdays` 非空合法 | 否 |
| A-04 | 空库，创建 `H-int3`（每 3 天，开始 2026-12-31）；月度统计断言分别注入今天 2026-12-21 与 2027-01-10 | 1) 保存；2) 检查 2026-12-29～2027-01-10 计划日；3) 今天=2026-12-21 时查看 2026-12 与 2027-01 月度统计；4) 今天=2027-01-10 时再查看 2026-12 与 2027-01 月度统计 | 12-31、2027-01-03、01-06、01-09 为计划日；跨年连续正确；今天=2026-12-21 时两个月的完成率分母均为 0（12-31 及 2027 年日期均为未来，不进分母）；今天=2027-01-10 时 2026-12 分母=1（12-31）、2027-01 分母=3（01-03/06/09），01-12 为未来不计入 | `start_date='2026-12-31'`、`interval_days=3`；`date` 均 `yyyy-MM-dd` | 否 |
| A-05 | 空库，创建 `H-future`（每 2 天，开始 2027-01-05，今天 2026-12-21） | 1) 保存；2) 查看今日（2026-12-21）与 2027-01-05 的今日页；3) 查看 2026-12 月历与统计；4) 查看连续天数/历史 | 2026-12-21～2027-01-04 不出现、不计 scheduled；2027-01-05 出现；月统计 2026-12 对该习惯无分母；连续天数 0 | 字段同 A-03 规则；无任何打卡记录 | 否 |
| A-06 | 库中有 `H-int2`（`weekdays='1,3,5'` 占位），已打卡 2026-12-21、12-23（今天 12-25 未打），并有 v2 备份样例 | 1) 编辑周期：每 2 天→每 3 天（开始日不变）；2) 查看历史打卡、今日列表、连续天数、月历/完成率；3) 再改开始日期为 2026-12-22；4) 再切换为“按星期（周一/三/五）” | 编辑保存成功，保存后 SnackBar 提示“周期已更新；历史打卡已保留，完成率与连续天数将按新周期重新计算”；两条历史打卡保留在 DB；新计划日立刻生效（12-21、24、27…→ 改开始日后 12-22、25…）；旧打卡落在非计划日时不再进完成率/连续天数，但历史记录页仍见；切换 weekdays 后 `interval_days/start_date/end_date` 变 NULL；无打卡被删除 | 每次保存 `rev+1`、`dirty=1`、`updated_at` 增大；`check_ins` 行数与 id 不变；切换后 `schedule_type='weekdays'` 且三个间隔字段 NULL、`weekdays='1,3,5'` | 可选 |
| A-07 | 空库，参数化开始日期 | 1) 开始 2024-02-28，每 2 天：检查 2024-02-28～03-03；2) 开始 2024-02-29，每 2 天：检查 02-29～03-04；3) 开始 2023-12-30，每 3 天：检查跨年到 2024-01-08；4) 用本地 23:59 与 00:00 两个时间调用 `isScheduledOn` | 1) 02-28、03-01、03-03 为计划日（闰日 02-29 不计）；2) 02-29、03-02、03-04；3) 12-30、01-02、01-05、01-08；4) 同一天结果相同；日历日差不受夏令时影响 | `start_date` 为真实日期（02-29 合法、02-30 非法） | 否 |
| A-08 | 库中有 `H-int2`（开始 2026-12-21），今天 2026-12-25 | 1) 今日页切到 2026-12-23（计划日），点习惯补卡；2) 切到 2026-12-24（非计划日）；3) 切到 2026-12-20（开始日前） | 12-23 显示该习惯，可打卡；12-24、12-20 不显示该习惯（不可通过 UI 打卡）；12-23 的补卡计入月完成率与连续天数 | `check_ins` 新增 `(H-int2, '2026-12-23')`，`deleted_at IS NULL`、`note=''`、`rev=1`、`created_at/updated_at>0`、`completed_at=created_at` | 可选 |
| A-09 | 库中有 `H-int2` 与 `H-mwf`，固定今天 2026-12-29；对若干计划日写入/撤销打卡 | 1) 让 `H-int2` 12-21、23、25 已打，12-27 漏打，12-29 已打；2) 让 `H-mwf` 所有计划日已打；3) 调 `currentStreak`/`longestStreak`/`monthSummary`/`completionTrend` | `H-int2` 当前连续=1（从 12-29 回溯，12-27 漏打断）；非计划日不打断；`H-mwf` 当前连续=从最早打卡至今天的全部计划日数；月完成率分母只含各习惯计划日（≤今天）；趋势中无计划日日期为 null | 计算只读；`check_ins.deleted_at` 过滤正确 | 否 |
| A-10 | 空库，建 `H-int2`（分类“健康”）与 `H-daily`（未分类） | 1) 对同一日期分别调用 `scheduledCountOn`、`doneCountOn`、`monthSummary`、今日页过滤、日历详情；2) 今日页按“健康/未分类/全部”筛选 | 各入口对计划日/完成数口径一致；分类筛选不改变统计口径；`H-int2` 在非计划日不计入分母/分子 | 无额外表；分类筛选仅基于 `habits.category_id` | 可选 |
| A-11 | 构造非法输入（UI 与模型/备份） | 1) 间隔天数输入 1、0、-1、366、空、非数字；2) 开始日期为空；3) 结束日期早于开始日期；4) 按星期模式下试图带 interval 字段（直接构造模型/备份） | UI 阻止保存并提示“周期天数需在 2–365 之间；每天请选择按星期”/“请选择开始日期”/“结束日期不能早于开始日期”；模型/备份校验拒绝 weekdays 模式携带非 NULL 间隔字段；合法最小值 2、最大值 365 可保存 | 保存失败时无写入、`rev` 不增加；校验失败的备份不写库 | 否 |
| A-12 | 先用 v1 代码/schema 建库：含 2 个习惯（每天、周一三五）与若干打卡；另有 v1 SharedPreferences 旧数据与 v1/v2 备份 | 1) 打开数据库触发 v1→v2 迁移；2) 查看两习惯的计划日、标签、今日页、月历、统计；3) 导入 v1（信封/扁平）与 v2 备份；4) 执行旧 SharedPreferences 迁移 | 迁移后旧习惯行为与迁移前完全一致；新列取默认；v1/v2 导入后同样为 weekdays 模式且行为一致；旧迁移规则（缺 weekdays 默认每天、非法 weekdays 拒绝、deleted:true→tombstone、失败重试幂等、旧 key 保留）全部不变 | `PRAGMA user_version=2`；`meta.schema_version='2'`；旧行 `weekdays/created_at/updated_at/rev/dirty/deleted_at` 未变；`schedule_type='weekdays'`，其余新列为 NULL/0/''；`check_ins.note=''`、`completed_at=created_at` | 否 |

## 3. B 组：打卡流程、日志、鼓励语、完成/待完成

| ID | 测试前提 | 操作步骤 | 预期结果 | 数据库验证点 | 真机 |
|---|---|---|---|---|---|
| B-01 | 今日页有 `H`（`precheck_enabled=true`，内容“先喝水再拉伸”，`post_note_enabled=false`） | 1) 点击 `H`；2) 在打卡前详情页点“取消”；3) 再次点击，点“完成打卡” | 第 1 步进入详情页，不产生打卡；第 2 步返回且不打卡、不发音；第 3 步完成打卡且事务成功时立即播成功音（若开），不弹日志弹层，习惯移入已完成 | 取消后无行；完成后恰好 1 行 `deleted_at IS NULL`、`note=''`、`rev=1`、`created_at=completed_at` | 可选 |
| B-02 | `H`（`precheck_enabled=false`，`post_note_enabled=false`） | 点击 `H` | 不经过详情页，直接完成打卡并移入已完成；SnackBar 提示成功（含鼓励语若有）；不弹日志弹层 | 同 B-01 第 3 步 | 可选 |
| B-03 | 4 个习惯覆盖 precheck × post_note 的四种组合 | 依次点击每个习惯并走完流程 | 仅 `precheck=true` 的习惯先进详情页；仅 `post_note=true` 的习惯在打卡后弹日志弹层；两者互不依赖；两者都关时直接打卡 | 每个习惯各 1 条有效打卡；无额外字段被误写 | 可选 |
| B-04 | `H1`、`H2`（均 `post_note_enabled=true`），今天未打卡（首次打卡） | 1) 打卡 `H1` 弹出日志弹层，输入“今天状态不错”点“保存”；2) 打卡 `H2` 弹出日志弹层，输入“abc”点“跳过” | 弹层显示习惯、日期、鼓励语（若开）、输入框；保存后弹层关闭并移入已完成；跳过也有有效打卡且不阻塞；`H2` 首次跳过时 `note` 必须为 `''` | `H1`：`note='今天状态不错'`、`rev=2`（首次创建 `rev=1`，保存日志再 `rev+1`）、`dirty=1`、`completed_at=created_at`、`updated_at` 增大；`H2`：`note=''`、`rev=1`（跳过不改记录）、`deleted_at IS NULL`、`completed_at>0` | 可选 |
| B-04B | `H`（`post_note_enabled=true`）今天已有 `note='保留我'` 的有效打卡，先撤销（`deleted_at` 非空）；使用递增可控时钟 | 1) 再次点击 `H`，日志弹层出现并检查预填内容；2) 点“跳过”；3) 再撤销并再次打卡，输入“新备注”点“保存” | 弹层预填“保留我”；跳过后仍为有效打卡，`note` 保持“保留我”（不得被清空），`created_at` 不变，`completed_at` 更新为本次时间；保存后 `note='新备注'`、`created_at` 仍不变、`completed_at` 为本次时间、行 id 不变 | 跳过后：`deleted_at IS NULL`、`note='保留我'`、`created_at`=原值、`completed_at`>原 `completed_at`、`rev` 递增；保存后：`note='新备注'`、`created_at` 不变、`completed_at` 同规则；`COUNT(*) WHERE habit_id=? AND date=?` 恒为 1 | 可选 |
| B-05 | `H`（`post_note_enabled=false`），已有有效打卡且 `note='旧日志'` | 1) 点已完成卡片打开完成详情；2) 点“编辑日志”，改为“新日志”保存；3) 清空内容保存 | 不因开关关闭而隐藏日志；可查看与编辑；空内容可保存为 `''`；完成详情即时更新 | `note` 依次为 `'旧日志'`→`'新日志'`→`''`；每次 `rev+1`、`dirty=1`、`updated_at` 更新；打卡行 id 不变 | 可选 |
| B-06 | `H`（`encouragement_enabled=true`，文本固定“每天一小步，也是在前进。”）与 `H-off`（关闭） | 1) 分别打卡；2) 查看完成详情与已完成卡片；3) 多次刷新/重开页面 | 开启者：完成详情、打卡成功弹层/SnackBar、已完成卡片显示同一固定句；未打卡前（含打卡前详情页 P4）不显示鼓励语；关闭者不显示；文本不随机变化 | `encouragement_enabled=1`、`encouragement_text` 原样；关闭者文本即使保留也不展示 | 可选 |
| B-07 | 今日 2 个应打卡习惯，均未打卡 | 1) 在“待完成”打卡 `H1`；2) 观察页签与计数；3) 在“已完成”对 `H1` 打开详情并撤销；4) 再观察 | 打卡后 `H1` 从待完成消失、出现在已完成；计数 `待完成 2→1`、`已完成 0→1`；撤销后 `H1` 从已完成消失、回到待完成；SnackBar 提供“查看”；进度条更新 | 打卡行 `deleted_at IS NULL`；撤销后同一行 `deleted_at IS NOT NULL`、`rev+1`、`updated_at` 更新 | 可选 |
| B-08 | `H` 今天已打卡并写有 `note='保留我'`，`precheck=false`，`post_note=true` | 1) 完成详情点“撤销打卡”，在确认框点“取消”；2) 再次点“撤销打卡”→确认；3) 查看历史记录/备份导出内容；4) 再次点击 `H` 打卡（日志弹层出现） | 取消不改变数据；确认后软删除并回到待完成；撤销后该行仍在 DB/备份中且 `note='保留我'`；再次打卡复用同一行（id 不变）、`created_at` 不变、`completed_at` 更新为再次打卡时间、日志弹层预填“保留我”；保存/跳过均可，完成后 `deleted_at IS NULL` | 撤销：`deleted_at` 非空、`note` 仍为“保留我”、`created_at` 与 `completed_at` 均保留；再打卡：同一 `id`、`deleted_at=NULL`、`created_at` 不变、`completed_at` 更新为再次打卡时间、`rev` 继续递增、`note` 保留；`COUNT(*) WHERE habit_id=? AND date=?` 恒为 1 | 可选 |
| B-09 | `H` 今天已有打卡记录（`note='旧'`），完成详情再次打卡入口 | 1) 尝试在今日页再次点击该习惯（此时为已完成卡片）；2) 通过历史弹层入口重复打卡（若可由代码触发两次 `checkIn`） | 已完成卡片点击只打开完成详情，不触发打卡；Repository `checkIn` 对已有效记录幂等返回 `alreadyChecked=true`，不重复插入、不弹日志、不修改 `rev` | `check_ins` 仍 1 行；`rev` 不变；无重复 `(habit_id,date)` 异常 | 否 |
| B-10 | `H` 历史有 3 条不同日期打卡（含日志/无日志）；另已归档习惯 `A` 有 1 条历史打卡；已软删除习惯 `D` 有 1 条历史打卡 | 1) 打开历史记录页（全部与单习惯两种）；2) 点击一条历史记录；3) 在历史记录详情编辑日志；4) 打开单习惯历史（`A`） | 列表按日期倒序显示日期、习惯、完成时间（`completed_at`，撤销后再次打卡显示新时间）、日志摘要；**已归档习惯 `A` 的记录出现在“全部历史”和单习惯历史中并标“已归档”**；已删除习惯 `D` 的记录不出现；今日/日历/统计不包含 `A`；历史记录详情只提供编辑日志，不提供撤销按钮；编辑保存成功且不改 `completed_at` | 历史只读来源 = 所有未软删除习惯（含 `archived=1`）的有效打卡；`D` 的 `check_ins` 行仍在库中；编辑更新 `note/rev/updated_at/dirty`，`completed_at` 不变 | 可选 |
| B-11 | 今天为 2026-12-25；`H` 在 2026-12-23 有计划日且未打卡 | 1) 今日页切到 12-23，打卡并写日志；2) 切到 12-24（非计划日）；3) 日期切到未来（如 12-27）点习惯 | 12-23 可补卡，完成时间/日志正确，已完成为该日记录；12-24 不出现该习惯；未来日期打卡按钮禁用并提示“未来日期不能打卡” | 12-23 新增/复活记录；未来日期不产生 `check_ins` 行 | 可选 |
| B-12 | `H`（post_note=true），快速连点打卡按钮/卡片 3 次 | 连续快速点击 | 只出现一次打卡结果与一个日志弹层；无重复行、无重复音效、无异常报错 | `check_ins` 1 行；`rev=1`（首次创建）或仅按设计递增一次 | 是 |

## 4. C 组：分类、左滑、归档、删除

| ID | 测试前提 | 操作步骤 | 预期结果 | 数据库验证点 | 真机 |
|---|---|---|---|---|---|
| C-01 | 无分类 | 1) 设置→习惯分类；2) 新建“健康”；3) 再新建“ 学习 ”（带空格） | 页面空态与新建成功；“健康”出现且排第一；名称按 trim 存储为“学习”；列表显示习惯数 0；编辑页/今日筛选出现两项 | `categories` 新增 2 行：`name` 已 trim、`sort_order` 0/1、`created_at/updated_at>0`、`rev=1`、`dirty=1`、`deleted_at=NULL` | 可选 |
| C-02 | 已有分类“健康”“学习” | 1) 编辑“健康”为“健康作息”；2) 尝试改名为空；3) 尝试改名为已有分类名“学习”；4) 新建分类 `study`，再尝试新建/改名为 `Study` | 改名成功，关联习惯显示更新；空名、精确重名、英文大小写不同重名均在弹窗内提示错误，不关闭弹窗、不写库 | 成功：`name` 更新、`rev+1`、`dirty=1`、`updated_at` 更新；失败：行不变；只有 `study` 写入 1 行 | 否 |
| C-03 | 分类“健康”下有 2 个活跃习惯、1 个已归档习惯，另有 1 个已软删除习惯关联该分类，已有打卡记录 | 1) 删除“健康”并在确认框点“取消”；2) 再次删除并确认 | 取消无变化；确认后分类消失；4 个习惯的 `category_id` 全部为 NULL，今日/编辑页显示“未分类”；打卡记录不变；习惯未删除；**界面只显示其中未删除的 3 个习惯（活跃 2 个 + 归档 1 个），已软删除习惯不重新出现，分类计数也只计这 3 个** | 单事务提交：4 行 habits `category_id IS NULL`、`rev+1`、`dirty=1`、`updated_at` 更新；分类行 `deleted_at` 非空、`rev+1`、`dirty=1`；`check_ins` 零变化；无孤儿引用 | 可选 |
| C-04 | 分类顺序为 健康(0)、学习(1)、运动(2) | 1) 拖动“运动”到最前；2) 重启应用/重新进入页面；3) 今日页查看筛选 chips 顺序 | 顺序变为 运动、健康、学习；重启后保持；今日筛选顺序同步；习惯归属不变 | 三行 `sort_order` 依次为 0/1/2，三行 `rev+1`、`dirty=1`、`updated_at` 更新；无其他行被误改 | 是（真实拖动手势） |
| C-05 | 分类 健康（含 `H1` 每天）、学习（含 `H2` 每天）、未分类（含 `H3` 每天），今天均应打卡，`H1` 已打卡 | 1) 依次点“全部/未分类/健康/学习”；2) 切“待完成/已完成”；3) 切换底部 tab 再回来；4) 重启应用 | 每个筛选只显示对应习惯且计数正确；“健康”下 `H1` 在已完成、`H2` 不出现；切换 tab 后筛选保留；重启后重置为“全部”；空分类显示“该分类下没有今日习惯”+“查看全部” | 不写数据库（筛选为页面内存状态） | 可选 |
| C-06 | 今日页有 2 张卡片 | 1) 左滑第 1 张卡片；2) 点击别处；3) 左滑第 1 张后再左滑第 2 张；4) 在有展开项时上下滚动列表 | 左滑只露出 编辑/归档/删除，不产生任何数据变化、不弹确认；点别处收起；同时只展开一行；滚动时收起 | 全程数据库无变化；`check_ins`、`habits.rev` 不变 | 是（真实手势与滚动冲突） |
| C-07 | 今日页 `H` 有待完成/已完成记录和日志 | 1) 左滑点“编辑”→进入编辑页并返回；2) 左滑点“归档”；3) 打开设置→已归档习惯；4) 确认历史记录/日历/统计不再包含该习惯 | 编辑页正常打开；归档后从今日/日历/统计消失，但在历史记录页仍可见并标“已归档”，SnackBar 提示并可“撤销”；归档列表出现该行；历史打卡仍在库；点“撤销”→恢复活跃并重新出现 | 归档：`archived=1, rev+1, dirty=1, updated_at` 更新；撤销：`archived=0`；`check_ins` 不变；恢复后统计恢复计数 | 可选 |
| C-08 | 归档列表有 `H`（含日志打卡） | 1) 左滑归档行，观察按钮；2) 点“恢复”；3) 再归档后左滑点“编辑”；4) 点击归档行主体 | 按钮为 编辑/恢复/删除；恢复后回到今日（当天是计划日则出现在待完成/已完成）；编辑可打开；点击行主体打开 P7 历史记录页并按该习惯筛选（无历史记录时显示空态），不打开 P6；恢复按钮与左滑操作不变 | `archived` 翻转并 `rev+1, dirty=1`；无打卡变化 | 可选 |
| C-09 | 今日页 `H` 有 2 条打卡与日志；另有已归档列表项 `A` | 1) 左滑 `H` 点“删除”→第一步点“取消”；2) 再次点“删除”→第一步“继续删除”→第二步点“返回”；3) 再次走到第二步点“确认删除”；4) 对归档 `A` 同样删除 | 前两次取消均无变化；确认后弹窗关闭/回到列表；SnackBar“已删除”；`H` 从所有列表/统计/历史消失；`check_ins` 仍保留；`A` 从归档列表消失；两步文案分别说明影响与不可撤销 | 删前无变化；删后 `habits.deleted_at` 非空、`rev+1`、`dirty=1`、`updated_at` 更新；`check_ins` 行数/字段（含 note）完全不变；归档项同样只置 `deleted_at` | 是（两步弹窗与手势） |
| C-10 | 完成详情弹层 | 1) 点击已完成卡片；2) 检查弹层内按钮 | 打开完成详情而非直接取消打卡；显示日期、完成时间、鼓励语（若开）、日志；按钮为 编辑日志/历史记录/撤销打卡；撤销需一次确认 | 仅打开弹层无数据库变化 | 可选 |
| C-11 | 用基线 `37d2ec0` 的 `kHabitIcons` 16 个旧图标码点，新建习惯并核对编辑页图标弹层 | 1) 逐个保存 16 个旧码点对应的图标；2) 打开图标选择弹层 P3；3) 查看编辑页与今日页渲染 | 16 个旧图标在 P3 中均可选中且能正确显示（旧码点全部命中），总数仍为 48（6 类 × 8）；不新增数据库字段，`icon_code_point` 存原码点 | `habits.icon_code_point` 与保存值一致；用旧备份（旧码点）导入后仍正确渲染 | 否 |

## 5. D 组：数据安全、迁移与备份

| ID | 测试前提 | 操作步骤 | 预期结果 | 数据库验证点 | 真机 |
|---|---|---|---|---|---|
| D-01 | 空库；准备 v1 备份（信封、扁平、无 version、缺 id、`deleted:true`、map 型 checkIns） | 逐份 `restoreFromBackup` 导入 | 全部支持；习惯新字段取默认（未分类、weekdays 模式、开关关、文本空）；打卡 `note=''`、`completed_at=created_at`；`deleted:true` 变 tombstone；v1 既有测试全过 | habits 新列默认值正确；check_ins.note=''、`completed_at=created_at`；`dirty=1`；原 tombstone 保留 | 否 |
| D-02 | 空库；准备 v2 备份（含归档/软删除习惯、tombstone 打卡、iv 等） | 导入 v2 备份；再导出为 v3 | 导入成功且行为与基线一致；分类为空；新字段默认；打卡 `completed_at = createdAtMs`；再次导出为 `version:3` 且字段完整 | 旧字段逐一相等；新列默认；`check_ins.completed_at = created_at`；`categories` 表空；tombstone 保留 | 否 |
| D-03 | 库中含：2 个分类（其中 1 个软删除）、3 个习惯（每天/interval/归档）、若干打卡（含 note、tombstone）、`sound_enabled='0'`、`device_id` | 1) `exportBackup()`；2) 新建另一临时库并导入；3) 对比两库数据；4) 检查 `sound_enabled` 与 `device_id` | 导出信封 `version:3`，四部分齐全；导入后 habits（全部新字段）、checkIns.note、checkIns.completedAtMs、categories（含 tombstone）、归档/删除状态逐项一致；`dirty` 全为 1；本机 `sound_enabled`、`device_id` 不被覆盖 | 逐行逐字段比对；`rev` 保持（<1 归 1）；`deleted_at`、`completed_at` 保持；三表行数一致 | 否 |
| D-04 | 基线库有数据；逐份构造非法 v3 备份 | 分别导入：① 缺 `categories`；② 缺 habits/checkIns；③ habits 引用不存在分类；④ 引用已删除分类；⑤ 重复分类 id；⑥ 有效分类重名；⑦ 分类 name 为空/超 20 字；⑧ intervalDays=1/0/366/字符串；⑨ interval 缺 startDate 或 startDate 非法；⑩ endDate<startDate；⑪ weekdays 模式带非 NULL intervalDays/startDate/endDate；⑫ precheckEnabled=true 且内容空；⑬ encouragementEnabled=true 且文本空；⑭ precheckContent>500 / note>500 / encouragementText>60 / note 非字符串；⑮ 重复习惯 id/打卡 id/(habitId,date)；⑯ 孤儿打卡；⑰ 非法日期 2026-02-30；⑱ `completedAtMs` 非整数、缺失于 v3 非法类型或小于 `createdAtMs`；⑲ 分类名仅大小写不同（`Study` 与 `study`） | 全部导入失败并给出对应 `FormatException`（`completedAtMs` 缺失/null 取 `createdAtMs` 属于合法默认，不在此列）；现有数据、缓存、监听器通知均不变 | 逐例断言三表与导入前完全一致；`notifications` 计数不增加 | 否 |
| D-05 | 基线库有数据 | 导入 `version:4`、`version:'3'`、`version:null`、`{}`、`{not-json`、未知版本字符串 | 全部拒绝；提示格式不正确；数据不变 | 三表不变；无通知 | 否 |
| D-06 | 基线库有数据 | 1) 导入空 v3（三数组均为空）不带 `allowEmpty`；2) 通过 UI 导入触发“确认清空数据？”后取消/继续；3) 导入仅有 1 个分类的 v3 | 1) 拒绝“备份为空…”；2) 取消不变，继续后清空三表；3) 仅分类不算空，正常覆盖导入（习惯/打卡清空、分类写入） | 1) 不变；2) 清空后三表计数 0；3) habits/checkIns 为 0、categories 为 1 | 可选 |
| D-07 | 基线库有数据与分类；构造 v3（含新习惯、打卡、分类） | 1) 在 `habits` 或 `categories` 插入前建触发器强制失败；2) 调 `restoreFromBackup`；3) 删除触发器；4) 检查库/缓存/通知 | 抛 `DatabaseException`；事务回滚，原 habits/checkIns/categories 全部保留；缓存未变、无通知；再次正常导入成功 | 三表行数与内容与导入前一致；全部记录 `dirty` 保持原值（未被部分置 1）；恢复成功后全为 1 | 否 |
| D-08 | 分类“健康”下有习惯、带打卡 | 建触发器使 `habits` 更新失败（或 categories 更新失败）；调用删除分类 | 事务回滚：分类仍有效、习惯 `category_id` 仍为“健康”、`rev` 不变；抛出异常由 UI 提示；移除触发器后重试成功 | `habits` 与 `categories` 均无部分更新 | 否 |
| D-09 | 准备 v1 SharedPreferences 旧数据（正常、缺 weekdays、非法 weekdays、deleted:true、损坏 JSON）与触发器 | 在 schema v2 新库上执行 `repo.load()` / `Migrator.run`（含失败后重试） | 既有全部迁移行为不变；迁移成功的数据新列取默认；失败不写 `migrated_from_prefs`、不丢旧 key、可重试；`INSERT OR IGNORE` 幂等 | 迁移后 `habits.schedule_type='weekdays'`、其余新列默认；`check_ins.note=''`；`migrated_from_prefs='1'` 仅在提交后写入 | 否 |
| D-10 | 用原生 SQL 建 v1 三表，写入旧习惯/打卡/元数据（不含 `schema_version`），关闭 | 1) 用 v2 `AppDatabase.openAt` 打开；2) 检查表结构、`user_version`、`meta`、旧数据；3) 再次打开确认不重复升级；4) 新库 `onCreate` 检查 | 升级成功：新增 categories 表、10+2 列（habits 10 列 + check_ins 2 列）、2 个索引；`PRAGMA user_version=2`；`meta.schema_version='2'`、`meta.sound_enabled='0'`（升级库与新建库都显式写入）；旧数据未变、新列默认；二次打开不重复；新库直接为 v2 结构且 `sound_enabled='0'` | `PRAGMA table_info(habits)` 含全部新列；`PRAGMA index_list(categories)` 含 `idx_categories_deleted_at` 与 `idx_categories_active_name`，且 `idx_categories_active_name` 的 `name` 列为 `COLLATE NOCASE`（`PRAGMA index_xinfo` 或插入 `Study` 后再插 `study` 必须被唯一约束拒绝，二者均验证）；`check_ins` 含 `note` 与 `completed_at`，旧打卡 `completed_at=created_at`，唯一键仍为 `(habit_id,date)`；新建库与升级库的 `meta.sound_enabled='0'` 均存在 | 否 |
| D-11 | 用原生 SQL 预置 v1 库，并预置**确定会导致迁移失败**的夹具：一张名为 `categories` 但缺少必要列的同名表（如仅 `id TEXT PRIMARY KEY`），使 `CREATE TABLE IF NOT EXISTS categories` 跳过、随后的 `CREATE INDEX ... ON categories (deleted_at)` 必然失败（不使用“预置视图”等行为依 SQLite 版本而异的夹具） | 1) 调 `AppDatabase.openAt`；2) 移除夹具后重试打开 | 首次打开抛异常；错误页/重试逻辑接管；重试（移除冲突表后）升级成功。失败后重新以 v1 打开检查：`user_version=1`、旧表旧数据完整、无新增半成品列/表，预置冲突表保持原样 | 迁移事务回滚：`habits`/`check_ins`/`meta` 逐行一致，无 `note`/`completed_at` 等新列残留，无 `idx_categories_*` 索引；重试成功后为完整 v2 结构且旧数据不变 | 否 |
| D-12 | v3 导出文本准备完毕；安装旧版（基线 `37d2ec0`）与新版本各一份（开发阶段构建测试包，本轮不构建） | 1) 用旧版导入 v3 文本；2) 用新版导入 v1/v2/v3；3) 查看导出/导入弹窗说明 | 旧版提示导入失败（格式不支持）；新版三种版本均成功（合法输入）；导出弹窗与导入弹窗显示 v3 单向兼容说明；导入预检弹窗必须展示版本、习惯数、打卡数、分类数四项（缺任一即失败） | 旧版库不变；新版分别正确写入/回滚 | 是 |
| D-13 | 新库与从 v1 升级的库；打卡成功音效默认值与开关 | 1) 读取 `meta.sound_enabled`（缺失或值）；2) 检查设置页开关初始状态；3) 打开开关→查库→重启应用；4) 恢复备份后查开关；5) 导出备份文本检查 `meta` | 新库与升级库均默认 `'0'`（关闭），设置页开关为关；打开后 `'1'`，重启保持开启；恢复备份后本机开关保持原值；导出文本 `meta` 不含 `sound_enabled` | `meta` 仅新增/更新 `sound_enabled`（默认 `'0'`）；恢复备份不触碰该键 | 可选 |
| D-14 | 真机，系统媒体音量开启；`H`（post_note 开/关各一） | 1) 开启音效后，对 `post_note=true` 习惯打卡：确认打卡事务成功提交后立即听到声音，且日志弹层尚未出现；2) 在日志弹层点“保存”，再次打卡后点“跳过”，分别确认不再播放；3) 撤销打卡，确认不播放；4) 打开打卡前详情后点“取消”，确认不播放；5) 归档、删除、重复点击已打卡习惯，确认不播放；6) 关闭开关后重复第 1 步，确认无声；7) 按系统媒体音量/静音/勿扰设置再打卡，记录实际表现；8) 连续成功打卡 5 次 | 开启时每次成功打卡仅在日志弹层出现前播放一次短音；日志保存/跳过、撤销、取消打卡前详情、归档、删除、重复点击均不播放；关闭开关后全部无声；遵循系统媒体音量与静音/勿扰行为，应用不自行检测或绕过；无卡顿或重复播放 | 无数据库副作用；开关值正确；打卡后 `completed_at` 为本次时间 | 是 |
| D-15 | 准备三份含零时间戳的备份：① v1 打卡 `createdAtMs=0`；② v3 打卡 `createdAtMs=0, completedAtMs=0`；③ v3 打卡 `createdAtMs=0, completedAtMs` 缺失 | 分别 `restoreFromBackup` 导入临时库，再导出检查 | 均导入成功；恢复后 `created_at > 0`（当前时间兜底）；`completed_at ≥ created_at` 且不为 0；显示完成时间不回退为 0/1970 年；再次导出为合法 v3 | 每条打卡满足 `0 < created_at ≤ completed_at`；备份时间归一化不改变备份中合法的 `completedAtMs`；再次导出/导入往返一致 | 否 |

## 6. 回归测试（每轮必跑）

- `flutter analyze`：无 issue。
- `flutter test`：既有测试全部通过（除按计划更新的 v3 版本断言），新增 A/B/C/D 自动化用例通过。
- 现有核心流程回归：新建/编辑习惯（不启用新功能）、每天/每周打卡、日期切换补卡、日历着色、月度统计/近 14 天趋势/连续天数、归档与恢复、v1/v2 备份导入、SharedPreferences 迁移。
- 旧习惯在升级后：图标（含旧 16 个码点映射）、颜色、名称、提醒、备注、归档、打卡记录、统计数字保持不变（截图或断言比对）。

## 7. 出口标准（进入代码完成/验收）

1. A–D 所有 **必须自动化** 的用例通过；真机项有记录（通过/已知问题/不通过）。
2. 没有 P0 缺陷：数据丢失、迁移失败无法重试、备份恢复后数据不一致、v1/v2 导入回归、打卡重复/丢失、归档/删除误删打卡。
3. 关键规则有对应测试：统一计划日函数、编辑周期不丢历史、撤销保留备注与再次打卡复用行、删除分类清空引用同事务、v3 往返、非法备份零写入、空备份/失败回滚。
4. 文档同步：`docs/db-schema.md`、`README.md`、`CHANGELOG.md`、`PROJECT_STATUS.md` 按开发阶段要求更新（本轮不更新）。


---

<!-- ===== FEATURE_001_ESTIMATE.md ===== -->

# FEATURE_001_ESTIMATE · 第一阶段工作量估算

> 范围：`FEATURE_001_SCOPE.md` 的 F01–F09 + 数据库 schema v2 + 备份 v3 + 测试。  
> 单位：**人日**（1 人日 ≈ 1 名熟悉本项目的 Flutter 开发者的 1 个有效工作日）。  
> 估算方法：按模块拆分设计与实现工作，分别给出设计、编码、单元测试、集成测试、真机验证，再给出乐观 / 基准 / 保守三种情景。并非对旧报告 10–15 人日的引用；本次重新按修订范围估算。  
> 不包含：积分系统、会员/云同步、通知触发、APK 上架签名、UI 视觉重设计、旧版兼容降级导出（v3→v2）。

## 1. 估算假设

- 1 名 Flutter 开发者，已熟悉 `37d2ec0` 代码结构（DAO + Repository + Provider + 4 页）。
- 使用现有依赖；仅 F09 可能新增 1 个音频播放依赖 `audioplayers`，需拉取/编译验证；若依赖无法构建，则暂缓声音功能（不临时引入原生方案，见 Q18），估算相应扣减 F09 与部分真机验证。
- 已有 `sqflite_common_ffi` 测试基础与备份/迁移测试风格，可复用。
- 测试以自动化为主，真机走查 1 轮 + 1 轮回归；不含多机型/多 Android 版本矩阵。
- 不含需求反复变更；评审返工按保守情景缓冲覆盖。

## 2. 按模块拆分（基准情景）

| 模块 | 内容 | 设计 | 编码 | 单元测试 | 集成测试 | 真机验证 | 基准合计 | 依赖 | 关键风险 |
|---|---|---:|---:|---:|---:|---:|---:|---|---|
| M0 数据层与迁移 | schema v2：`categories` 表、`habits` 10 列、`check_ins` 2 列（`note`、`completed_at`）、`meta`；数据表、字段、模型映射、基础 DAO 与 Repository（含 `completed_at` 与撤销/再打卡底层写库）；v1→v2 迁移与失败回滚；旧 SharedPreferences 迁移不受影响 | 0.5 | 2.0 | 1.1 | 0.5 | — | **4.1** | 无 | 迁移 DDL 回滚、旧迁移回归、缓存与 note/completed_at 映射、数据层测试 |
| M1 备份 v3 | v3 导出/解析/校验/缺省值；v1/v2 兼容；空备份三表口径；`replaceAll` 含分类；设置页提示与摘要 | 0.3 | 1.0 | 1.0 | 0.3 | — | **2.6** | M0、F02 字段、F03/F04/F05/F06 字段 | 校验遗漏、旧版不可导入的沟通、既有“拒绝 v3”测试调整 |
| F01 图标扩充 | 48 个图标分组定义、图标选择弹层、旧图标兼容 | 0.3 | 0.5 | 0.2 | 0.1 | 0.1 | **1.2** | 无（仅编辑页） | 图标集合使用 Material Icons（Q1 已锁定），需校验旧 16 个全部保留 |
| F02 分类管理 | 分类 CRUD 页面、排序、今日筛选、删除清空引用（事务）、编辑页分类选择 | 0.3 | 1.2 | 0.5 | 0.3 | — | **2.3** | M0、P1/P2 | 拖动排序手势、唯一名/排序写入失败回滚 |
| F03 自定义周期 | 统一 `isScheduledOn`、`daysBetween`、周期编辑 UI、全部统计/日历/连续天数接入、补卡一致性 | 0.3 | 1.2 | 0.8 | 0.4 | — | **2.7** | M0、M1 | 统计口径遗漏、闰年/跨年、修改周期后历史口径 |
| F04 打卡前详情 | 开关 + 文本字段、P4 页面、保存校验、打卡流程接入 | 0.1 | 0.4 | 0.3 | 0.1 | 0.1 | **1.0** | M0、P1 | 与其他状态组合、空内容异常数据 |
| F05 打卡后日志 | 日志 UI、备注编辑、备注保留规则的业务测试（读取/保存/跳过、撤销后再次打卡预填的规则验证；读取复活记录的 `note`、写入弹层预填） | 0.2 | 1.0 | 0.5 | 0.3 | — | **2.0** | M0、M1 | 备注保留边界（规则测试归属本模块）；弹层防误关 |
| F06 鼓励语 | 开关 + 固定文本、默认句、展示位置、校验 | 0.1 | 0.3 | 0.2 | 0.1 | — | **0.7** | M0、F05 弹层 | 展示位置不一致 |
| F07 已完成列表与历史 | 待完成/已完成分段、卡片状态、完成详情 P6、历史记录 P7（含已归档习惯）、撤销入口及页面状态变化（只测页面交互与导航，不重复测 M0/F05 的数据语义） | 0.2 | 1.0 | 0.3 | 0.2 | 0.2 | **1.9** | M0、F04、F05、F06 | 点击语义变化、页签/日期切换、历史数据量 |
| F08 左滑/归档/删除 | 自写滑动组件、编辑/归档/删除、归档列表、归档撤销 SnackBar、两步删除确认 | 0.2 | 1.0 | 0.4 | 0.2 | 0.2 | **2.0** | P1、归档逻辑已有 | 滑动与纵向滚动冲突、误触、删除文案/二次确认 |
| F09 成功音效 | 音效资源（自制/CC0）、播放服务、全局开关 meta（默认关闭）、设置项；事务提交成功后立即播放、再弹日志弹层 | 0.1 | 0.4 | 0.1 | 0.1 | 0.1 | **0.8** | 音频依赖/资源 | 新依赖引入、静音模式、资源授权 |
| 集成回归与真机 | 全功能联调、回归基线核心流程、旧数据兼容性、真机 1 轮 + 回归 1 轮 | — | — | — | 1.5 | 1.0 | **2.5** | 以上全部 | 跨模块回归与未预期回归 |
| **合计** | | **2.6** | **10.0** | **5.4** | **4.1** | **1.7** | **23.8** | | |

> 说明：编码 10.0 人日里包含 UI 实现与状态管理；单元测试 5.4 人日对应 `FEATURE_001_TEST_PLAN.md` 的 A/B/C/D 自动化用例；集成 4.1 人日含跨模块联调与回归；真机 1.7 人日。基准合计 23.8 人日（约 5 个自然周，单人）。

### 2.1 职责边界与测试归属（避免重复计费）

| 模块 | 负责内容 | 不负责 / 不重复计费 |
|---|---|---|
| M0 | 数据表、字段、模型映射、基础 DAO 和 Repository（含 `completed_at` 字段、迁移回填、撤销/再打卡底层写库） | 日志 UI、备注保留业务测试、已完成/撤销页面流程 |
| M1 | 备份 v3 导出/解析/校验/恢复（含 `completedAtMs` 默认值与校验） | 迁移、界面交互（仅导出/导入弹窗文案） |
| F05 | 日志 UI、备注编辑、备注保留规则的业务测试 | `check_ins` 表结构与字段映射（M0）；撤销入口与页面状态（F07） |
| F07 | 已完成列表、完成详情、撤销入口及页面状态变化 | 备注保留与再打卡数据语义（F05/M0） |

测试只归属一次：数据层与迁移测试归 M0；备份测试归 M1；周期测试归 F03；备注保留业务测试归 F05；页面交互与状态测试归 F07；分类/左滑/归档/删除测试归 F02/F08；声音测试归 F09；跨模块回归与真机归“集成回归与真机”。

本次最终修订按上述边界重新核算：M0 增加 `completed_at`（4.0→4.1），F07 去掉与 F05/M0 重叠的撤销数据语义测试（2.0→1.9），其余不变，基准合计仍为 **23.8 人日（约 24 人日）**。

## 3. 三情景估算

| 情景 | 触发条件 | 设计 | 编码 | 单测 | 集成 | 真机 | 合计（人日） |
|---|---|---:|---:|---:|---:|---:|---:|
| **乐观** | `audioplayers` 一次接入即可构建通过（不失败，不引入替代实现）；Material Icons 48 个直接可用（无需绘制）；分类排序用简单上下移动而非拖动；P7 历史页简化为复用日期切换；少量 UI 返工 | 2.0 | 8.0 | 4.0 | 3.4 | 1.6 | **约 19**（19.0） |
| **基准** | 按本设计全部实现；新增 1 个音频依赖；拖动排序；独立 P7；1 轮真机 | 2.6 | 10.0 | 5.4 | 4.1 | 1.7 | **约 24**（23.8） |
| **保守** | `audioplayers` 接入真机表现反复与素材许可核对（若依赖无法构建，按 Q18 暂缓 F09，不计入替代实现）；滑动组件与列表滚动冲突返工；备份校验与旧测试调整反复；真机发现迁移/恢复/零时间戳归一化缺陷需修复；旧图标码点映射排错；需求小改 | 3.5 | 14.0 | 7.0 | 6.0 | 2.8 | **约 33**（33.3） |

**乐观情景明细（合计 19）：** 数据层 3.0、备份 2.0、F01 0.8、F02 1.6、F03 2.0、F04 0.7、F05 1.5、F06 0.5、F07 1.5、F08 1.5、F09 0.5、集成真机 3.4 = 19.0。  
**保守情景明细（合计 33.3）：** 数据层 5.5、备份 3.4、F01 1.6、F02 3.0、F03 3.6、F04 1.4、F05 2.8、F06 1.0、F07 2.8、F08 2.8、F09 1.3、集成真机 4.1 = 33.3。

**对外建议口径：19–24–33 人日；排期按基准 24 人日 + 约 15% 缓冲 ≈ 27–28 人日（约 5.5 周单人）**。若同时进行其他任务，自然周顺延。

## 4. 关键依赖与建议实施顺序

```mermaid
flowchart LR
  M0[M0 数据层与迁移] --> M1[M1 备份 v3]
  M0 --> F03[F03 周期]
  M0 --> F04[F04 打卡前详情]
  M0 --> F06[F06 鼓励语]
  M0 --> F02[F02 分类]
  F04 --> F05[F05 打卡后日志]
  F05 --> F07[F07 已完成列表/历史]
  F07 --> F08[F08 左滑/归档/删除]
  M0 --> F08
  F01[F01 图标] --> F02
  F09[F09 音效] --> F07
  M1 --> F05
  F05 --> F06
```

建议里程碑：

1. **M1（数据基础）**：M0 + M1 + A 组与 D 组大部分测试（约 6.7 人日基准）。未通过迁移/备份测试前不做 UI。
2. **M2（打卡主链路）**：F03 + F04 + F05 + F06 + F07（约 8.3 人日基准），完成 B 组与 A 组剩余。
3. **M3（管理体验）**：F01 + F02 + F08 + F09（约 6.3 人日基准），完成 C 组与真机 D-14。
4. **M4（收尾）**：集成回归、真机、文档同步（2.5 人日基准）。

## 5. 可简化或延后的功能（节省估算）

| 选项 | 做法 | 预估节省（人日） | 影响 |
|---|---|---:|---|
| 延后 F01 图标扩充 | 沿用现有 16 个 Material 图标，仅保留分组结构设计 | 1.0–1.2 | 不满足 F01，但零风险 |
| 延后 F09 成功音效 | 先用 SnackBar 视觉反馈；音效放后续 | 0.8–1.3 | 不满足 F09 |
| 简化分类排序 | 用“上移/下移”按钮或按名称排序代替拖动 | 0.4–0.6 | 仍可排序，交互略弱 |
| 简化历史记录 | 不建 P7 独立页面，仅通过今日日期切换 + 完成详情查看 | 0.8–1.0 | 满足大多数“查看历史”，但跨日期找记录不够方便 |
| 简化左滑实现 | 仅今日页支持左滑（归档列表保留现有“恢复”按钮，不做左滑/编辑/删除） | 0.4–0.6 | 归档列表少两个入口 |
| 延后 F06 鼓励语 | 第二阶段再加 | 0.5–1.0 | 不满足 F06 |
| 音效依赖受阻 | 按 Q18 暂缓 F09，不用原生方案或系统点击声替代 | 0.8–1.3 | 不满足 F09，需后续再启用 |
| 不做真机控件测试，仅手工走查 | 仍保留 1 轮真机 | 0.3–0.5 | 风险略增 |

不建议简化的部分：备份 v3 校验与事务回滚、v1→v2 迁移测试、周期统一判定、撤销备注语义、删除二次确认、删除分类的引用清理——这些是数据安全与正确性的底线。

## 6. 与旧估算的差异

- 旧报告给出 10–15 人日，未拆分模块/测试/真机，且未包含：备份 v3 与完整非法校验、v1→v2 迁移与回滚测试、已完成/历史页面、撤销/复用行/备注保留链路、两步删除与滑动组件。本修订把这些纳入后，基准升至约 24 人日。
- 若审查希望回到 15 人日左右：可采用“可简化/延后”中的 F01 延后 + F09 延后 + 简化历史页 + 分类上下移动 + 简化归档滑动 + 仅手工走查，约节省 3.7–4.6 人日，仍约 19–20 人日；需审查确认缩减范围后的 F01/F06/F09 等验收项。
- 三种情景均为估算，不是承诺；实际以拆分后的任务看板逐项确认。

## 7. 估算风险清单

1. 音频依赖引入（联网拉包/原生构建）与真机静音模式表现。
2. 自写滑动操作与列表滚动、点击、长按的手势冲突。
3. 备份 v3 校验面较大，遗漏一项就可能“合法但错误”的数据入库。
4. 周期统一判定若漏改任一统计/页面入口，会出现今日与统计不一致。
5. 既有测试“拒绝未知版本 3”需有意更新，不能被误当作回归失败或随意删除。
6. DB 迁移失败的错误页与重试是新启动路径，需要真机/集成测试；本轮不实现，只设计。
7. 音效素材来源与许可记录（须自制或 CC0/可商用并记录来源）；图标已锁定 Material Icons（Q1），不涉及原创绘制。


---

<!-- ===== FEATURE_001_OPEN_ISSUES.md ===== -->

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
