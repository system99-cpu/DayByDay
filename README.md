# 每日小习惯

面向 Android 的个人习惯打卡 App 骨架，参考“小日常”的功能结构，本地优先、零运维、无需服务器。

## 当前已实现

- 今日页：习惯列表、一键打卡/撤销、日期切换补卡、当日完成进度
- 习惯编辑：名称、图标、颜色、每周频率（每天/工作日/周末/自定义）、提醒时间、备注
- 习惯操作：长按编辑、归档、软删除
- 日历页：月历完成度着色、按月切换、月度完成统计、选中日期详情
- 统计页：本月完成率、近 14 天完成趋势图、各习惯连续/最长连续天数
- 设置页：JSON 备份导出/导入（复制粘贴文本）、归档恢复
- 数据：SQLite（`sqflite`）三张表 `habits` / `check_ins` / `meta`；schema 与迁移设计见 `docs/db-schema.md`。每条记录带 UUID、`created_at`、`updated_at`、`rev`、`dirty`、`deleted_at`，为未来同步预留；旧 SharedPreferences 数据启动时一次性自动迁移（可重复执行、失败回滚、旧数据保留）
- 单元测试：打卡、连续天数、持久化与备份往返

## 零运维同步方案（后续阶段）

- 首选：WebDAV（坚果云等个人云盘）同步同一份备份 JSON，不需要自己运维服务器
- 备选：导出/导入备份文件；同局域网可用 Syncthing 在两台手机间同步
- 如未来要多端实时同步，再考虑 Supabase 免费层或自建轻量后端，接口层（`HabitStore` / 仓库）已解耦

## 开发

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug   # 产物: build/app/outputs/flutter-apk/app-debug.apk
```

## 尚未实现（后续迭代）

- 本地定时提醒通知（目前只保存提醒时间）
- 桌面小组件、积分/成就体系、主题装扮、日记
- WebDAV 自动同步、真实上架所需的签名与隐私合规
