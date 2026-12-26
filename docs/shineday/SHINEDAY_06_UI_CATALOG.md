# SHINEDAY_06 · 页面目录、截图索引、控件说明与导航关系

> 真机实测：小习惯 / Small Daily 7.1.4（`com.android.yzd.habit`），Android 17 真机 1256×2808。  
> 截图共 110 张，位于 `docs/shineday/screenshots/`，Markdown 中以相对路径引用。  
> 注意：多处截图右下/中部可见第三方 BreakTimer 悬浮球“Not started”，不属于本应用；系统英文导致界面中英混排。

## 1. 页面目录（按截图编号）

| 编号/截图 | 页面/弹层 | 入口 | 关键控件/内容 |
|---|---|---|---|
| `01_home.png` | 首页（今日） | 底部导航“首页” | 收件箱、今日日期、`+`、日常打卡、努力值 `0/0`、搜索、显示已完成眼睛开关、分类分组、习惯卡片网格 |
| `02_mine.png` | 我的 | 底部导航“我的” | 学霸模式、设置齿轮、昵称/坚持天数/努力值、会员横幅、习惯管理/回顾统计/效率工具 |
| `03_all.png` | 全部（进行中） | 底部导航“全部” | In progress/已归档、二级标签（全部/习惯组/分类）、习惯列表、共计坚持 |
| `04_focus.png` | 专注引导 | 底部导航“专注” | 正计时/倒计时/番茄钟/自定义四步引导 |
| `05_focus_main.png` | 专注主页面 | 专注 | 计时显示、计时/备注/换背景/后台、选择习惯、手动添加、开始计时、番茄图标 |
| `06_stats_time.png` | 统计-时间统计 | 底部导航“统计” | 三页签、日/周/月/年/自定义、累计专注、图表、更多 |
| `08_focus_time_stats.png` | 时间统计（专注进入） | 专注右上角番茄图标 | 同上，无底部导航、有返回 |
| `09_create_top.png` | 添加菜单 | 首页 `+` | 习惯组、习惯库、自定义添加、补打卡、待办、倒数日、随记、自习室、Team check-in、时间统计、打卡周报、我的一天 |
| `10_create_page.png` | New habit（新建） | 添加菜单→自定义添加 | 图标、名称、外观、完成方式、周期、数量、计时、分类、提醒、高级选项、激励自己、保存 |
| `11_create_scroll1.png` ~ `13_create_scroll3.png` | 新建页滚动 | 新建页 | 提醒、高级选项、计时选项、打卡后弹日志、打卡前显示详情、保存 |
| `14_create_mid.png` | 新建页中部 | 新建页 | 数量/周期/分类/提醒行 |
| `15_repeat_picker.png` | 选择周期/结束时间 | 新建→周期行 | 按周期完成：每天/每周/每月/每年/自定义；结束时间：指定结束日期/永不结束/取消 |
| `16_repeat_custom.png` | 自定义周期 | 选择周期→自定义周期 | 周期开始于日期、7/10/14/15/21 快捷、N 天滚轮、预览、取消/确定 |
| `17_repeat_weekly.png` | 每周提示 | 选择周期→每周 | toast “已设置为每周” |
| `18_precheck_detail_existing_habit.png` | 打卡详情（已有习惯） | 首页点“复习 DBT” | 长文详情、稍后再说 |
| `19_create_again.png` | 新建（切换方式后） | 新建页 | 完成方式切换后的布局 |
| `20_type_habit.png` | 完成方式=习惯 | 新建页 | 每天目标打卡数量、打卡周期 |
| `21_target_count.png` | 设置目标数量 | 数量行 | 数量输入、说明、每次预设增加数量 |
| `22_type_free.png` | 完成方式=随意 | 新建页 | 每次打卡数量 |
| `23_target_goal_count.png` | 目标数量设置 | 目标方式→数量 | 每天目标数量、计量单位、预设增量、更多设置 |
| `24_goal_number.png` | 数量输入框 | 设置目标数量页 | 数字输入弹窗 |
| `25_unit_picker.png` | 计量单位滚轮 | 数量设置→单位 | 篇/次/分钟等 |
| `26_preset_increment.png` | 预设增量 | 数量设置 | 每次预设增加数量 |
| `27_more_settings.png` | 更多设置 | 数量设置→查看更多设置 | 弹日志、点击习惯弹打卡器、打卡数量递减 |
| `28_advanced.png` | 高级用户（会员页） | 高级功能设置/会员入口 | 套餐、权益入口、活动 |
| `29_vip_benefits.png` | 会员权益表 | 会员页 | 套餐价格、权益清单 |
| `31_more_icons.png` | 更多图标-默认 | 外观→更多图标 | 12 个图标分类页签、图标网格 |
| `31b_icon_tabs_more.png` | 更多图标-其他分类 | 图标页横向滑动 | 分类页签与图标 |
| `icon_tab_美妆.png` / `icon_tab_运动.png` | 图标分类示例 | 图标页 | 美妆/运动图标网格 |
| `32_custom_appearance.png` | 自定义外观 | 外观→自定义 | 11 色块、#Hex、7 个图标、上传本地图标提示 |
| `33_emoji.png` | emoji 选择 | 外观→emoji | 页签：笑脸/情感表情/吐舌头/用手遮脸/中性表情 |
| `34_create_topright.png` | 新建页右上角 | 新建页滚动 | 图标/保存 |
| `35_category_manage.png` | 习惯分类 | 我的→习惯分类 | 7 个预设分类、拖动把手、习惯数、编辑/删除、拖动提示、FAB |
| `36_custom_category_vip_gate.png` | 自定义分类会员拦截 | 分类管理 `+` | 跳转会员/权益页 |
| `37_reminder_add.png` | 添加提醒时间 | 新建页→提醒 `+` | 时/分滚轮，取消/确定 |
| `38_reminder_more.png` / `39_reminder_more_scroll.png` | 提醒管理 | 新建页→更多提醒 | 提醒列表、高级提醒、剩余点数 0、点数充值、电话 13 点、短信 10 点 |
| `40_points_recharge.png` | 点数充值 | 提醒管理→点数充值 | 6 档充值 |
| `41_create_named.png` | 已填名称的新建页 | 新建页 | 名称、默认图标、分类 |
| `42_precheck_on.png` | 开启打卡前详情 | 新建页 | 打卡前显示详情开关 |
| `43_after_save.png` | 保存详情内容后 | 新建页 | 显示“已添加 1 段内容”、编辑详情内容行 |
| `44_precheck_detail_editor.png` | 编辑详情内容 | 新建页→编辑详情内容 | 空态、底部文字/待办/图片/声音/视频 |
| `45_detail_text_editor.png` | 详情文字块 | 添加文字 | 文本样式（加粗/列表/待办）、上移/下移/删除 |
| `46_detail_text_filled.png` | 已填写详情 | 文字块输入 | 输入内容 |
| `47_detail_saved.png` | 详情保存后 | 详情编辑→保存 | 已添加 1 段内容 |
| `48_oneword_editor.png` | 激励自己编辑 | 新建页底部 | 默认随机句子、输入框、保存 |
| `49_oneword_custom.png` | 自定义激励语 | 编辑激励自己 | `You rock` |
| `50_after_save.png` | 保存 DBDTest 后 | 新建页→保存 | 首页新增习惯（测试） |
| `51_checkin_precheck.png` | 打卡详情 | 首页点开启详情的习惯 | 名称、详情、完成打卡、稍后再说 |
| `52_checkin_post_note.png` | 打卡成功/日志弹窗 | 完成打卡后 | Complete time、统计、已累积完成 1 天、写日志、写详细日志、Save、撤销打卡、不再显示、关闭 |
| `53_note_typed.png` | 已填日志 | 成功弹窗输入 | `Feeling good` |
| `54_after_note_saved.png` | Save 后首页 | 成功弹窗→Save | 已完成习惯从待完成列表消失 |
| `55_home_eye_toggle.png` | 显示已完成 | 首页眼睛开关 | 已完成卡片带绿色对勾、`1 days completed`、toast |
| `56_effort_points.png` | 心愿商店 | 首页 `0/0` | 努力值 0、使用说明、空态、添加心愿 |
| `57_effort_stats.png` | 努力值统计 | 心愿商店 | 概览/记录/排名；当前努力值、累计获得/惩罚/心愿消费、公式、近 7 天趋势 |
| `58_wish_add.png` | 添加心愿类型 | 心愿商店 `+` | 普通心愿（努力值兑换）/习惯奖励心愿（连续打卡） |
| `59_effort_records.png` | 努力值记录 | 努力值统计→记录 | 全部/奖励/惩罚/奖惩/心愿消费，空态 |
| `60_effort_rank.png` | 努力值排名 | 努力值统计→排名 | 空态 |
| `61_completed_detail.png` | 已完成详情 | 点已完成习惯 | 已完成、今日已完成可随时回来回顾、知道了、激励语 |
| `62_longpress_habit.png` | 打卡器 | 长按习惯 | 打卡时间（可修改）、统计、Check-in failed/Skip check-in/Retroactive check-in、Required today/Completed/Default check-in、自定义数量、记录日志、打卡、取消打卡、激励语 |
| `63_checkin_time_edit.png` | 打卡时间选择器 | 打卡器→打卡时间 | 时/分选择，CANCEL/OK |
| `64_undo_confirm.png` | 选择要取消的打卡 | 打卡器→取消打卡 | 当天记录行、可多选、全选、已选 0/1、取消/确认取消 |
| `65_undo_selected.png` | 已选中待取消 | 撤销弹窗 | 已选 1/1 |
| `66_after_undo.png` | 撤销后首页 | 确认取消 | DBDTest 回到待完成 `0 days completed` |
| `67_swipe_left.png` | 首页左滑（测试） | 首页卡片左滑 | 未出现操作按钮，触发打卡详情 |
| `68_swipe_right.png` | 首页右滑（测试） | 首页卡片右滑 | 无操作/回弹 |
| `69_all_after.png` | 全部（含测试习惯） | 全部 | DBDTest 行 |
| `70_all_category_filter.png` | 全部-按分类筛选 | 全部→After getting up | 只显示该分类习惯与“＋ 添加习惯” |
| `71_all_swipe_left.png` | 全部列表左滑 | 全部→左滑行 | 归档 / 编辑 / 删除 |
| `72_edit_habit_top.png` | Editing habits（编辑） | 左滑→编辑 | 标题、字段布局、已打卡统计 |
| `73_edit_habit_scroll.png` | 编辑页底部 | 编辑页滚动 | 归档 / 删除 / 保存 |
| `74_delete_confirm.png` | 删除确认 | 左滑→删除 | 你将永久删除该习惯；cancel / sure（仅一步） |
| `75_archive_result.png` | 归档后列表 | 编辑→归档 | 习惯从 In progress 移除 |
| `76_archived_tab.png` | 已归档页签 | 全部→已归档 | 归档习惯、“往左滑动可激活或移至分组” |
| `77_archived_swipe_left.png` | 已归档左滑 | 已归档→左滑 | 移至分组 / 激活 |
| `79_inprogress_after_restore.png` | 恢复后进行中 | 已归档→激活 | 习惯回到进行中 |
| `80_settings.png` ~ `82_settings_scroll2.png` | 设置 | 我的→齿轮 | 样式设置、一天的开始时间、时区、密码锁、儿童锁、桌面小组件、显示角标、NFC、Agent 服务、Other settings、数据与重置、退出登录 |
| `83_style_settings.png` | 样式设置-主题 | 设置→样式设置 | 自定义背景、强度滑块、主题风格页签 |
| `84_sound_settings.png` | 样式-声音 | 样式→声音 | 3 个声音开关、自定义打卡声音、内置音效列表 |
| `85_habit_style.png` | 样式-习惯 | 样式→习惯 | 简洁模式、天数显示、本周打卡一览、名称滚动、剩余时间、打卡完成之后消失、底部撤销条 |
| `86_content_style.png` | 样式-内容 | 样式→内容 | 待办、随记、轮播图开关 |
| `87_ritual_style.png` | 样式-仪式 | 样式→仪式 | 节日/爆炸/礼炮/落雨/关闭、播放时机 |
| `88_data_reset.png` / `89_data_reset_scroll.png` | 数据与重置 | 设置→数据与重置 | 重新计算、单独清理、恢复默认设置、清除全部本地数据 |
| `91_other_settings.png` | Other settings | 设置→Other settings | 长按排序、桌面组件跟随首页、极速启动、重置锁密码 |
| `92_profile.png` | 个人资料 | 我的→头像 | 会员状态、同步状态、昵称、账号、性别、修改密码、账户安全、微信绑定 |
| `93_mine_bottom.png` | 我的页底部 | 我的下滑 | 个人中心布局、家庭计划、组队、智能硬件、更多设置、反馈、请杯咖啡、关于 |
| `95_more_settings.png` | 更多设置（=设置页） | 我的底部/齿轮 | 同设置页 |
| `96_diary.png` | 我的日记 | 我的→习惯日记 | 共 N 篇、按习惯卡片显示篇数、导出、日记开关 |
| `97_diary_habit_notes.png` | 某习惯日志列表 | 我的日记→习惯 | 共 N 篇、日期、时间、内容、右上角导出 |
| `98_diary_menu.png` | 日记开关 | 我的日记→书本图标 | 按习惯的开关列表 |
| `99_note_detail.png` | 记录日志 | 日志列表→某条 | 日期时间、写日志、模板、正文、照片/视频、录音/选择文件、保存 |
| `100_diary_export.png` | 导出拦截 | 我的日记→导出 | 会员/权益页 |
| `101_today_card.png` | 今日卡片 | 我的→今日卡片 | Today's card、日期、双语句子、用户名、我的卡包/RECEIVE、History Card |
| `102_makeup.png` | 补打卡 | 添加菜单→补打卡 | 习惯补签/时间记录/心情记录、选择习惯、Check-in date（支持多天）、Check-in time、Check-in count、SAVE |
| `103_makeup_date_picker.png` | 补签日期日历 | 补打卡→Check-in date | 月/年、农历/今天、星期行、取消/确定 |
| `104_after_delete.png` | 删除后列表 | 删除→sure | DBDTest 移除 |
| `105_home_clean.png` | 删除后首页 | 删除后返回 | 用户数据恢复原状 |
| `106_completed_visibility_toggle.png` | 显示已完成开关状态 | 首页眼睛/样式-习惯 | 已完成显示切换 |
| `107_habit_style_state.png` | 样式-习惯开关状态 | 样式→习惯 | 打卡完成之后消失开关 |
| `108_my_day.png` | 我的一天 | 统计→我的一天 | 星期行、日期标题、工具图标（心情/周视图/分享/时间线分享）、时间线打卡项、Write something... |
| `109_weekly_report.png` | 习惯周报 | 统计→习惯周报 | 周报/月报/年报、示例数据、完成度、与上周持平、每习惯完成数量/完成率 |
| `110_date_switcher.png` | 日期标题跳转会员 | 首页日期标题 | 高级用户（会员页） |

## 2. 页面导航关系图

```mermaid
flowchart LR
  subgraph Tabs[底部 5 个 Tab]
    H[首页]
    A[全部]
    F[专注]
    S[统计]
    M[我的]
  end
  H -->|+| Add[添加菜单]
  Add --> New[New habit]
  Add --> MakeUp[补打卡]
  Add --> Tools[待办/倒数日/随记/自习室]
  Add --> Quick[Team/时间统计/打卡周报/我的一天]
  H -->|点习惯| Detail[打卡详情]
  Detail -->|完成打卡| Post[打卡成功/日志弹窗]
  Post -->|写详细日志| Log[记录日志]
  Post -->|撤销打卡| Undo[选择要取消的打卡]
  H -->|长按习惯| Checker[打卡器]
  Checker --> Undo
  Checker --> TimePicker[打卡时间]
  H -->|0/0| Wish[心愿商店]
  Wish --> Effort[努力值统计]
  H -->|日期标题| VIP[高级用户]
  A -->|左滑行| Actions[归档/编辑/删除]
  A -->|已归档→左滑| ArchivedActions[移至分组/激活]
  Actions --> Edit[Editing habits]
  Edit --> Confirm[删除确认]
  M --> Settings[设置]
  M --> Diary[我的日记]
  M --> Categories[习惯分类]
  M --> Card[今日卡片]
  M --> Profile[个人资料]
  Profile --> VIP
  Categories -->|+| VIP
  Diary --> Note[记录日志]
  Diary -->|导出| VIP
  Settings --> Style[样式设置]
  Settings --> Reset[数据与重置]
  Settings --> Other[Other settings]
  S --> Time[时间统计]
  S --> MyDay[我的一天]
  S --> Report[周报/月报/年报]
  F --> Time
  F --> FocusMain[专注主页面]
```

## 3. 关键控件说明（通用）

| 控件 | 出现位置 | 行为 |
|---|---|---|
| 顶部 `+`（`btnRightImage`） | 首页 | 打开添加菜单 |
| 今日日期标题（`homeTitleRow`） | 首页 | 实测跳转会员页（不是日期选择器） |
| 努力值胶囊（`homeHabitEffort`） | 首页 | 打开心愿商店 |
| 搜索（`homeHabitSearch`） | 首页 | 搜索习惯（未输入验证） |
| 显示已完成开关（`homeHabitHide`） | 首页 | 切换首页是否显示已完成习惯（toast 提示） |
| 底部分类标签 | 全部 | 横向滚动、单选筛选；选分类后显示“＋ 添加习惯” |
| 左滑手势 | 全部/已归档 | 显示行内操作（归档/编辑/删除；移至分组/激活） |
| 长按手势 | 首页卡片 | 打开打卡器；全部列表在开启“Long-press sort”时用于排序（未验证） |
| 打卡器结果标签 | 打卡器 | Check-in failed / Skip check-in / Retroactive check-in（用于标记异常打卡结果，未点击验证） |
| 多选撤销弹层 | 取消打卡 | 支持全选与多选历史记录后一起取消 |
| `RecyclerView`/列表 | 全部、我的日记、统计 | 刷新偶有延迟（归档后曾见旧数据，重启恢复） |

## 4. 未覆盖页面（无截图）

- 首次启动/登录/注册/权限弹窗。
- 待办、倒数日、随记、自习室、习惯库、习惯组详情、我的目标。
- 家庭计划、多人组队打卡、Team check-in、智能硬件、NFC 智能卡贴。
- 关于我们、问题反馈、请杯咖啡、个人中心布局。
- 计时/番茄钟完整操作与计时结果页。
- 月报/年报详情、周报详情页、时间统计“更多”。
- 今日卡片领取（RECEIVE）与历史卡片、我的卡包。
- 补打卡“时间记录/心情记录”页签与保存结果。
- 会员购买/支付流程、提醒点数充值支付流程。
- 密码锁、儿童锁、桌面小组件添加、通知触发。
