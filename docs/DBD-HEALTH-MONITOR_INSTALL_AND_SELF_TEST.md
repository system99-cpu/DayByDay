# 红圈（健康监测）安装与自测文档

- 日期：2026-12-24
- 范围：Android 红圈健康监测崩溃预防修复后的安装与自测
- 状态：JVM 单元测试已通过；真机/模拟器场景待用户自测

## 1. 构建前提

- 代码在 mac 工作区运行。
- 使用 Android Studio 自带的 JBR：
  - `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`
  - `ANDROID_HOME="$HOME/Library/Android/sdk"`
- 模拟器 `Medium_Phone_API_37.0` 可用，也可用真机。

## 2. 构建与安装

### 方式 A（推荐，Android Studio）

1. 打开 `flutter/android` 工程。
2. 连接设备或启动模拟器。
3. 点 Run，安装 debug 包。

### 方式 B（命令行）

如果已有 APK，可跳过构建，直接安装。

```bash
cd flutter/android
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
./gradlew :app:assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

注意：该命令可能触发 Flutter 相关构建任务。如果只想装包，优先用 Android Studio 或已有 APK。

## 3. 首次授权

安装后打开 App，按提示开启：

- 通知权限
- 悬浮窗权限（红圈显示）
- 使用情况访问权限
- 电池优化白名单
- 通知监听权限（导航监听用）

## 4. 自测用例

| 编号 | 场景 | 操作 | 预期 |
|---|---|---|---|
| T1 | 前台服务启动 | 开启健康监测 | 屏幕出现红圈，通知栏有常驻通知，无崩溃 |
| T2 | 红圈隐藏/恢复 | 切换到全屏或来电界面再返回 | 红圈按规则隐藏并恢复 |
| T3 | 来电打断 | 用另一台设备打电话进来 | 不崩溃；监测按暂停规则处理 |
| T4 | 导航通知监听 | 打开导航 App 开始导航 | 能读取导航通知；关闭导航后恢复 |
| T5 | 权限被拒 | 拒绝通知/悬浮窗权限 | 不崩溃，有提示 |
| T6 | 权限被撤回 | 在系统设置里关闭已授权限再回 App | 不崩溃，状态正确刷新 |
| T7 | 休眠恢复 | 息屏一段时间后亮屏 | 红圈与监测恢复正常 |
| T8 | 杀进程重启 | 划掉 App 后重新打开 | 状态一致，无异常通知 |
| T9 | 监听断开 | 系统里关闭通知监听权限后重新打开 App | 不崩溃，状态正确 |
| T10 | 长时间运行 | 保持开启 30 分钟以上 | 无崩溃、无明显卡顿或崩溃重启 |

## 5. 抓日志（出问题时用）

```bash
adb logcat -c
adb logcat > ~/Desktop/breaktimer_test.log
```

复现问题后按 Ctrl+C 停止，把日志和崩溃时间点一起反馈。

## 6. 结果记录模板

```text
设备/系统版本：
构建方式：
T1 通过/失败：
T2 通过/失败：
...
崩溃位置（如有）：包名 + 时间 + logcat 关键行
```

## 7. 备注

- 本次修复只做防御性改动（空值检查、异常捕获拓宽、重复注销保护），未改产品规则、权限、Service 和 Manifest。
- 所有真机/模拟器场景尚未验证，需按上表验证。
- 如果某个用例失败，记录用例编号和 logcat 后再定位。
