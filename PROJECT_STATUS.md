# PROJECT STATUS

- 项目：至千里 / DayByDay
- 日期：2026-12-22
- 当前阶段：FEATURE-001 M3 已有条件验收通过；DBD-UX-FIX-001 Stage B 待审查批准
- 所在路径：`~/Developer/Projects/DayByDay`
- Git 基线：`main` 分支，HEAD `37d2ec0420d770334d341000a69b03c4020fd393`（工作区存在未提交修改与未跟踪文件，未清理）
- 数据库 schema 版本：`2`（`AppDatabase.version = 2`，`PRAGMA user_version = 2`）
- 数据表：`habits` / `check_ins` / `meta`
- Android applicationId：`com.funny.habit.daily_habit`
- Android 桌面显示名：至千里

## 进度

| 阶段 | 内容 | 状态 |
|---|---|---|
| 1 | 数据模型、SQLite、项目结构 | 已完成 |
| 2 | 今日、习惯管理、打卡 | 已完成 |
| 3 | 日历、统计 | 已完成（待人工走查） |
| 4 | 备份、恢复、归档 | 已完成 |
| 5 | UI 打磨、测试、APK、FEATURE-001 M3 真机验收 | 已完成（有条件验收，部分项未验证） |
| 6 | 本地提醒通知 | 未开始（当前仅保存 reminder 字段） |
| 7 | WebDAV 同步 / 多端合并 | 未开始（`mergeFromRemote` 仅预留接口） |

## 验证状态（2026-12-22，HONOR BKQ-AN20 / Android 17 / arm64-v8a）

- `flutter analyze`：通过，No issues found!
- `flutter test`：通过，142/142
- `flutter build apk --debug`：成功
- APK：`build/app/outputs/flutter-apk/app-debug.apk`，179,519,637 bytes，构建时间 2026-12-22 13:11:35
- 安装方式：`adb install -r`，保留数据
- M3 真机验收：有条件通过；未验证项作为已知缺口保留

## M3 已验证通过

- Home 空状态、创建习惯、48 图标选择器
- 打卡、进度、Snackbar
- 历史记录
- 左滑编辑/归档/删除
- P6 完成详情、鼓励语、日志、撤销、重打预填
- 预检流程
- 待完成/已完成分区与计数
- 归档与恢复
- 两步软删除
- 备份导出与导入预检
- F02 分类创建/重命名/删除（排序/筛选未测）
- 设置页音效开关条目存在

## M3 未验证缺口

1. F01 旧图标 codepoint 兼容（无旧数据）
2. F02 分类排序与筛选
3. F03/F07 指定/未来/历史日期显示与打卡限制
4. F09 音效播放、关闭不播放、重启持久化
5. 备份实际恢复与恢复后数据核对

## 下一阶段待办

1. 用户审查并批准 DBD-UX-FIX-001 Stage B
2. B1：打卡音效，默认开启，保留关闭开关
3. B2：首页单行横向 Tab 改造
4. B3：Android 本地习惯提醒功能（含权限、重启恢复、提示音选择与试听）
5. 可选：用临时活跃习惯补测 M3 未验证项（日期、分类排序/筛选、备份恢复）
6. 上架前：签名、隐私政策、App 备案等合规事项

## 已知风险 / 备注

- ADB 黑盒交互对 Flutter 语义支持有限，部分控件不可直接识别
- 音效需人工听测；ADB 无法客观确认播放
- 备份恢复需使用独立临时数据验证，避免破坏用户数据
- 日期行为需在有活跃习惯时验证
- 临时习惯 `TestHabit 也 VY` 已软删除，以 tombstone 形式保留在数据库与备份，UI 不显示
- F08 删除为 `softDeleteHabit`（`deleted_at`），与归档 `setArchived` 分离
- 仅 Android，无 iOS 工程
- 备份导出/导入目前通过文本复制粘贴，尚无文件选择器
- 旧版 SharedPreferences key 在迁移成功后仍保留作灾难恢复，尚未清理
- B3 精确闹钟权限未预先授权；先评估普通定时通知是否满足需求
- 文档说明：`docs/db-schema.md` 为第一阶段 v1 原始设计稿，已被 `docs/feature-001/FEATURE_001_DATA_MODEL.md` 的 schema v2 设计取代；代码与冻结设计一致为 v2