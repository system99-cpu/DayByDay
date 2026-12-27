import 'package:flutter/material.dart' hide Text;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n_text.dart';
import '../services/reminder_notification_service.dart';
/// 用户选择“不再提示”后写入的本地标记（旧版本使用的布尔键，仅作兼容读取，不再屏蔽弹窗）。
const String kNotificationPromptSuppressedKey =
    'notification_startup_prompt_suppressed';

/// 用户选择“不再提示”时记录当时的应用版本；版本变化（升级/更新/重装）后重新提示。
const String kNotificationPromptSuppressedVersionKey =
    'notification_startup_prompt_suppressed_version';

/// 启动时检查通知权限：未授权时弹窗提示。
/// - 未勾选“不再提示”：每次启动都提示。
/// - 勾选“不再提示”：当前版本内不再提示；升级/更新/重新安装后重新提示。
class NotificationPermissionPrompt extends StatefulWidget {
  const NotificationPermissionPrompt({
    super.key,
    required this.child,
    this.service = const ReminderNotificationService(),
  });

  final Widget child;
  final ReminderNotificationService service;

  @override
  State<NotificationPermissionPrompt> createState() =>
      _NotificationPermissionPromptState();
}

class _NotificationPermissionPromptState
    extends State<NotificationPermissionPrompt>
    with WidgetsBindingObserver {
  bool _checking = false;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPermission());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleResume();
    }
  }

  Future<void> _handleResume() async {
    if (!_dialogOpen) {
      await _checkPermission();
      return;
    }
    // 弹窗开着时去系统设置开启权限，返回后自动关闭弹窗。
    final permission = await widget.service.getNotificationPermissionStatus();
    if (!mounted) return;
    if (permission.isGranted && _dialogOpen) {
      _dialogOpen = false;
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<String> _currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return '${info.version}+${info.buildNumber}';
    } catch (_) {
      return 'unknown';
    }
  }

  Future<void> _checkPermission() async {
    if (_checking) return;
    _checking = true;
    try {
      while (mounted) {
        final prefs = await SharedPreferences.getInstance();
        final currentVersion = await _currentVersion();
        // 仅当用户在当前版本勾选过“不再提示”时跳过；旧布尔标记一律忽略。
        final suppressedVersion =
            prefs.getString(kNotificationPromptSuppressedVersionKey);
        if (suppressedVersion != null &&
            suppressedVersion == currentVersion) {
          break;
        }
        final permission = await widget.service
            .getNotificationPermissionStatus();
        if (!mounted) break;
        // 非 Android 或通道不可用时无法判断，不弹窗。
        if (!permission.platformSupported) break;
        if (permission.isGranted) {
          if (_dialogOpen) {
            _dialogOpen = false;
            Navigator.of(context, rootNavigator: true).pop();
          }
          break;
        }
        if (_dialogOpen) break;
        _dialogOpen = true;
        final result = await showDialog<_PromptResult>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _NotificationPromptDialog(permission: permission),
        );
        _dialogOpen = false;
        if (!mounted || result == null) break;
        if (result.dontAskAgain) {
          await prefs.setString(
            kNotificationPromptSuppressedVersionKey,
            currentVersion,
          );
          // 清理旧版本遗留的永久屏蔽标记。
          await prefs.remove(kNotificationPromptSuppressedKey);
        }
        if (result.action != 'open' || result.dontAskAgain) break;
        if (permission.canRequestPermission) {
          await widget.service.requestNotificationPermission();
          // 回到循环：仍未授权时再次提示，直到勾选“不再提示”。
        } else {
          await widget.service.openNotificationSettings();
          // 从系统设置返回时由 resumed 触发重新检查。
          break;
        }
      }
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PromptResult {
  const _PromptResult(this.action, {this.dontAskAgain = false});

  final String action;
  final bool dontAskAgain;
}

class _NotificationPromptDialog extends StatefulWidget {
  const _NotificationPromptDialog({required this.permission});

  final ReminderNotificationPermission permission;

  @override
  State<_NotificationPromptDialog> createState() =>
      _NotificationPromptDialogState();
}

class _NotificationPromptDialogState extends State<_NotificationPromptDialog> {
  bool _dontAskAgain = false;

  String get _message {
    final p = widget.permission;
    if (p.status == ReminderNotificationPermissionStatus.unknown) {
      final detail = (p.error == null || p.error!.isEmpty) ? '' : '：${p.error}';
      return '无法确认通知权限状态$detail。请在系统设置中检查“至千里”的通知权限。';
    }
    return '提醒功能需要通知权限。如果没有获得这个授权，就无法实现提醒功能。当前未开启通知权限，到点提醒将无法显示。请允许“至千里”发送通知。';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 返回键等同“稍后”，保留“不再提示”的勾选状态。
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.pop(
          context,
          _PromptResult('later', dontAskAgain: _dontAskAgain),
        );
      },
      child: AlertDialog(
        key: const ValueKey('notification-permission-dialog'),
        title: const Text('开启通知权限'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_message),
            CheckboxListTile(
              key: const ValueKey('notification-prompt-suppress'),
              value: _dontAskAgain,
              onChanged: (value) =>
                  setState(() => _dontAskAgain = value ?? false),
              title: const Text('不再提示'),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('notification-prompt-later'),
            onPressed: () => Navigator.pop(
              context,
              _PromptResult('later', dontAskAgain: _dontAskAgain),
            ),
            child: const Text('稍后'),
          ),
          TextButton(
            key: const ValueKey('notification-prompt-open'),
            onPressed: () => Navigator.pop(
              context,
              _PromptResult('open', dontAskAgain: _dontAskAgain),
            ),
            child: const Text('去开启'),
          ),
        ],
      ),
    );
  }
}