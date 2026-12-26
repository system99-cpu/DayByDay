# HANDOFF

- 项目：至千里 / DayByDay（`~/Developer/Projects/DayByDay`）
- 更新日期：2026-12-24
- Git 基线：`main`，HEAD `37d2ec0420d770334d341000a69b03c4020fd393`（工作区有未提交修改与未跟踪文件）
- 本次未做 Git 提交

## 本次完成：红圈健康监测崩溃预防

### 生产代码（防御性修改，不改产品规则、权限、Service、Manifest）

- `flutter/android/app/src/main/kotlin/com/breaktimer/breaktimer/OverlayForegroundService.kt`
  - `onDestroy()`：`unregisterReceiver` 包裹 `runCatching`
  - `buildNotification()`：字符串资源读取包裹 `runCatching`，缺失时回退默认文案
  - 新增 `setSuspendRequestedForTest()` 测试辅助
- `flutter/android/app/src/main/kotlin/com/breaktimer/breaktimer/NavigationNotificationListener.kt`
  - `onListenerConnected()`：异常捕获拓宽为 `Exception`；`activeNotifications` 空值保护
  - `onDestroy()`：新增 `destroying` 守卫；`InvitationBridge` 与 `publishState` 包裹 `runCatching`
- `flutter/android/app/src/main/kotlin/com/breaktimer/breaktimer/CommunicationBridge.kt`
  - `hasPendingTicker()` 改为内部 `tickerPending` 布尔跟踪，替代 `handler.hasCallbacks()`

### 测试修正

- `OverlayForegroundServiceModeTest`：由 `buildNotification` 资源回退解决
- `NavigationNotificationListenerTest`：由 `destroying` 守卫解决
- `CommunicationBridgeLifecycleTest`：`fakeNow` 由 6000 调整为 7000（5s 阈值需 7s 激活）
- `HealthMonitorSuspendTest`：改用 `setSuspendRequestedForTest()`，避免 Robolectric 隐式 Service 生命周期触发 refresh；修正 FGS 状态预期

### 验证

- 【实测】`:app:testDebugUnitTest`：182 个测试全部通过，`BUILD SUCCESSFUL`
- 【未验证】真机/模拟器场景（T1–T10）尚未执行，见 `docs/DBD-HEALTH-MONITOR_INSTALL_AND_SELF_TEST.md`

## 下一步

1. 按 `docs/DBD-HEALTH-MONITOR_INSTALL_AND_SELF_TEST.md` 在模拟器或真机走查 T1–T10。
2. 如有失败用例，收集用例编号与 `adb logcat` 日志定位。
3. 用户确认后再按任务范围提交代码与文档。
4. 可选：把本次记录同步到 `PROJECT_STATUS.md`。

## 关键参数

- Gradle 命令：
  ```bash
  cd flutter/android
  export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
  export ANDROID_HOME="$HOME/Library/Android/sdk"
  export PATH="$ANDROID_HOME/platform-tools:$PATH"
  ./gradlew :app:testDebugUnitTest
  ```
- 通信保护进入阈值 5000ms，退出阈值 10000ms
- 模拟器：`Medium_Phone_API_37.0`
