# GitHub 云端开发规范（CLOUD_DEVELOPMENT）

## GitHub 负责

- 源码管理。
- 开发修改。
- 自动化测试（`flutter analyze`、`flutter test`、Android 单元测试）。
- Android 编译。
- Release APK 构建。
- APK 签名校验。
- Artifact 保存（保留 14 天）。
- 测试日志与构建报告。

## 本机 Mac 负责

- 查看和轻量检查代码。
- 阅读任务报告。
- 管理本地文档和备份。
- 连接 Android 手机。
- 真机安装与验收。
- 必要时执行轻量 Git 操作。

## 原则

- 原则上不在 Mac 上执行大型 Flutter、Gradle 构建和大规模测试。
- 大型构建与测试在 GitHub Actions 云端执行。

## 工作流

- 文件：`.github/workflows/android-build.yml`
- 触发：push 到 main、pull_request、workflow_dispatch
- test job：flutter analyze、flutter test、Android 单元测试
- release job：仅 main 推送与手动触发；构建正式签名 APK，校验证书 SHA-256，上传 Artifact
- 不创建 GitHub Release。

## 获取测试安装包

1. 打开 GitHub 仓库 Actions 页面。
2. 选择最近一次成功的 Run。
3. 在 Artifacts 区下载对应 APK。
4. 在 Android 设备上安装。

## 构建失败

- 查看 Actions 日志与 Step Summary。
- 不擅自更改仓库权限、Secrets、Actions 设置或工作流。