import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/app_database.dart';
import '../db/backup_codec.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n_text.dart';
import '../models/habit.dart';
import '../services/backup_file_service.dart';
import '../services/reminder_notification_service.dart';
import '../services/reminder_scheduler_service.dart';
import '../services/reminder_sound_service.dart';
import '../services/sound_service.dart';
import '../state/habit_repository.dart';
import '../utils/reminder_sound.dart';
import '../widgets/confirm_dialogs.dart';
import '../widgets/swipe_action_tile.dart';
import 'categories_page.dart';
import 'habit_edit_page.dart';
import 'history_page.dart';
/// 设置页：习惯（分类/音效）、数据备份、已归档习惯管理、关于。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.previewPlayer});

  /// 可选注入的试听播放器（测试用）；为空时使用真实播放器。
  final SoundPlayer? previewPlayer;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with WidgetsBindingObserver {
  String? _openSwipeId;
  String? _appVersion;
  final ReminderNotificationService _notificationService =
      const ReminderNotificationService();
  final ReminderSchedulerService _schedulerService =
      const ReminderSchedulerService();
  final BackupFileService _backupFiles = const BackupFileService();
  late final SoundPlayer _previewPlayer;
  ReminderNotificationPermission _notificationPermission =
      const ReminderNotificationPermission.unknown();
  CalendarPermission _calendarPermission =
      const CalendarPermission.unknown();

  String _languageLabel(AppLanguage language) {
    switch (language) {
      case AppLanguage.system:
        return '跟随系统';
      case AppLanguage.zh:
        return '中文';
      case AppLanguage.en:
        return 'English';
    }
  }

  String get _backupVersion => 'v${BackupCodec.currentVersion}';
  String get _schemaVersion => 'v${AppDatabase.version}';
  String get _supportedBackupVersions => [
        for (var v = 1; v <= BackupCodec.currentVersion; v++) 'v$v',
      ].join(' / ');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _previewPlayer = widget.previewPlayer ?? AudioplayersSoundPlayer();
    LocaleController.instance.addListener(_onLanguageChanged);
    _loadAppVersion();
    _loadNotificationPermission();
    _loadCalendarPermission();
  }

  @override
  void dispose() {
    LocaleController.instance.removeListener(_onLanguageChanged);
    WidgetsBinding.instance.removeObserver(this);
    _previewPlayer.dispose();
    super.dispose();
  }

  void _onLanguageChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统通知设置返回后刷新权限状态。
    if (state == AppLifecycleState.resumed) {
      _loadNotificationPermission();
      _loadCalendarPermission();
      }
  }

  void _setLanguage(AppLanguage language) {
    LocaleController.instance.setLanguage(language);
    if (mounted) setState(() {});
  }

  static const String _githubUrl = 'https://github.com/system99-cpu';

  Future<void> _openGithub() async {
    try {
      final ok = await launchUrl(
        Uri.parse(_githubUrl),
        mode: LaunchMode.externalApplication,
      );
      if (ok || !mounted) return;
    } catch (_) {
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('无法打开链接，请重试')),
    );
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => _appVersion = '${info.version}+${info.buildNumber}');
    } catch (_) {
      // 读取失败时保留占位符，不影响设置页其它内容。
    }
  }

  Future<void> _loadNotificationPermission() async {
    final permission =
        await _notificationService.getNotificationPermissionStatus();
    if (!mounted) return;
    setState(() => _notificationPermission = permission);
  }

  Future<void> _openNotificationSettings() async {
    final ok = await _notificationService.openNotificationSettings();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开系统通知设置')),
      );
    }
    await _loadNotificationPermission();
  }

  Future<void> _loadCalendarPermission() async {
    final permission = await _schedulerService.getCalendarPermissionStatus();
    if (!mounted) return;
    setState(() => _calendarPermission = permission);
  }

  Future<void> _requestCalendarPermission() async {
    final permission = await _schedulerService.requestCalendarPermission();
    if (!mounted) return;
    setState(() => _calendarPermission = permission);
    if (!permission.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('需要日历权限才能创建系统提醒')),
      );
    }
  }

  Future<void> _openCalendarSettings() async {
    final ok = await _schedulerService.openCalendarSettings();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开日历权限设置')),
      );
    }
    await _loadCalendarPermission();
  }

  String _calendarStatusText(CalendarPermission permission) {
    switch (permission.status) {
      case CalendarPermissionStatus.granted:
        return '已允许日历提醒，系统日历将按时提醒';
      case CalendarPermissionStatus.denied:
        return '未允许日历权限，无法创建系统提醒，点击申请';
      case CalendarPermissionStatus.unknown:
        return permission.error ?? '无法获取日历权限状态';
    }
  }

  String _notificationStatusText(ReminderNotificationPermission permission) {
    switch (permission.status) {
      case ReminderNotificationPermissionStatus.granted:
        return '已允许显示提醒通知';
      case ReminderNotificationPermissionStatus.denied:
        if (!permission.permissionGranted) {
          return '尚未允许显示提醒通知，点击前往系统设置开启';
        }
        return '系统通知已关闭，点击前往系统设置开启';
      case ReminderNotificationPermissionStatus.unknown:
        return permission.error ?? '无法获取通知权限状态';
    }
  }

  Future<void> _previewCheckInSound(String soundId) async {
    await _previewPlayer.playSound(soundId);
  }

  Future<void> _showCheckInSoundPicker(HabitRepository repo) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('选择提示音'),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in kCheckInSounds)
                  ListTile(
                    key: ValueKey('sound-option-${option.id}'),
                    selected: repo.checkInSoundId == option.id,
                    leading: Icon(
                      repo.checkInSoundId == option.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: Text(option.name),
                    subtitle: Text(option.description),
                    trailing: IconButton(
                      key: ValueKey('sound-preview-${option.id}'),
                      tooltip: tr('试听'),
                      icon: const Icon(Icons.play_circle_outline),
                      onPressed: () => _previewCheckInSound(option.id),
                    ),
                    onTap: () async {
                      unawaited(_previewCheckInSound(option.id));
                      try {
                        await repo.setCheckInSound(option.id);
                      } catch (_) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('设置失败，请重试')),
                        );
                      }
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAboutDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('关于'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  key: const ValueKey('about-version'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.info_outline),
                  title: const Text('至千里'),
                  subtitle: Text(
                    'DayByDay · 版本 ${_appVersion ?? '—'} · 本地存储 · 数据仅保存在本机\n'
                    '备份格式 $_backupVersion · 数据库 schema $_schemaVersion',
                  ),
                ),
                const Divider(height: 1),
                const ListTile(
                  key: ValueKey('about-developer'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.person_outline),
                  title: Text('开发者'),
                  subtitle: Text('风 · 本项目由风开发'),
                ),
                const Divider(height: 1),
                const ListTile(
                  key: ValueKey('about-feedback-email'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.mail_outline),
                  title: Text('反馈邮箱'),
                  subtitle: SelectableText('systg@163.com'),
                ),
                const Divider(height: 1),
                const ListTile(
                  key: ValueKey('about-wechat'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.chat_bubble_outline),
                  title: Text('微信号'),
                  subtitle: SelectableText('Relightway'),
                ),
                const Divider(height: 1),
                ListTile(
                  key: const ValueKey('about-github'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.public),
                  title: const Text('GitHub'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('最新版程序及其他程序'),
                      Text(
                        _githubUrl,
                        style: const TextStyle(color: Colors.blue),
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: _openGithub,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _showTestNotificationOptions() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('系统默认声音'),
              subtitle: const Text('使用系统默认通知声音'),
              onTap: () => Navigator.pop(sheetContext, 'default'),
            ),
            ListTile(
              leading: const Icon(Icons.notifications_off_outlined),
              title: const Text('静音'),
              subtitle: const Text('只显示通知，不发出声音'),
              onTap: () => Navigator.pop(sheetContext, 'mute'),
            ),
            ListTile(
              leading: const Icon(Icons.music_note_outlined),
              title: const Text('自定义声音'),
              subtitle: const Text('选择系统通知铃声后发送'),
              onTap: () => Navigator.pop(sheetContext, 'custom'),
            ),
            ListTile(
              leading: const Icon(Icons.clear_all),
              title: const Text('取消测试通知'),
              onTap: () => Navigator.pop(sheetContext, 'cancel'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'cancel') {
      final ok = await _notificationService.cancelTestNotification();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? '已取消测试通知' : '取消失败')),
      );
      return;
    }
    String? soundUri;
    String? soundName;
    if (choice == 'mute') {
      soundUri = kReminderSoundMuteUri;
      soundName = '静音';
    } else if (choice == 'custom') {
      final selection =
          await ReminderSoundService().pickNotificationSound();
      if (!mounted) return;
      if (selection == null) return;
      soundUri = selection.uri;
      soundName = selection.name;
      if (isMuteReminderSoundUri(soundUri)) {
        soundName = '静音';
      }
    }
    await _sendTestNotification(soundUri: soundUri, soundName: soundName);
  }

  Future<void> _sendTestNotification({String? soundUri, String? soundName}) async {
    final result = await _notificationService.showTestNotification(
      title: tr('测试习惯'),
      body: tr('到时间打卡了'),
      soundUri: soundUri,
      soundName: soundName,
    );
    if (!mounted) return;
    final String message;
    if (result.sent) {
      message = result.fallback
          ? '测试通知已发送（自定义声音不可用，已使用系统默认声音）'
          : '测试通知已发送';
    } else if (result.permissionDenied) {
      message = '通知权限未开启，无法显示通知';
    } else {
      message = '测试通知发送失败：${result.message ?? result.status}';
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
    await _loadNotificationPermission();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final scheme = Theme.of(context).colorScheme;
    final archived = repo.archivedHabits;

    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        actions: [
          PopupMenuButton<AppLanguage>(
            key: const ValueKey('language-menu'),
            tooltip: tr('语言'),
            onSelected: _setLanguage,
            itemBuilder: (context) => [
              for (final option in const [
                (AppLanguage.system, '跟随系统'),
                (AppLanguage.zh, '中文'),
                (AppLanguage.en, 'English'),
              ])
                PopupMenuItem<AppLanguage>(
                  key: ValueKey('language-${option.$1.name}'),
                  value: option.$1,
                  child: Row(
                    children: [
                      Expanded(child: Text(option.$2)),
                      if (LocaleController.instance.language == option.$1)
                        const Icon(Icons.check, size: 18),
                    ],
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.language, size: 18),
                  const SizedBox(width: 4),
                  const Text('语言'),
                  const SizedBox(width: 4),
                  Text(_languageLabel(LocaleController.instance.language)),
                ],
              ),
            ),
          ),
        ],
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification &&
              _openSwipeId != null) {
            setState(() => _openSwipeId = null);
          }
          return false;
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (repo.legacyMigrationError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: scheme.onErrorContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        repo.legacyMigrationError!,
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],
            _groupTitle('习惯', scheme),
            _card(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: const Text('习惯分类'),
                  subtitle: const Text('管理分类与拖动排序'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    setState(() => _openSwipeId = null);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CategoriesPage(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 56),
                SwitchListTile(
                  key: const ValueKey('sound-switch'),
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('打卡成功音效'),
                  subtitle: const Text('开启后，打卡成功时播放一段短提示音'),
                  value: repo.soundEnabled,
                  onChanged: (value) async {
                    try {
                      await repo.setSoundEnabled(value);
                    } catch (_) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('设置失败，请重试')),
                      );
                    }
                  },
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: const ValueKey('sound-select'),
                  leading: const Icon(Icons.music_note_outlined),
                  title: const Text('提示音'),
                  subtitle: Text(checkInSoundOptionById(repo.checkInSoundId).name),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showCheckInSoundPicker(repo),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _groupTitle('数据备份', scheme),
            _card(
              children: [
                ListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('导出备份'),
                  subtitle: Text('保存或复制全部数据的 JSON 文本（格式 $_backupVersion）'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showExport(context, repo),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('导入备份'),
                  subtitle: Text(
                    '选择备份文件或粘贴文本覆盖当前数据（支持 $_supportedBackupVersions）',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showImport(context, repo),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _groupTitle('已归档习惯（${archived.length}）', scheme),
            _card(
              children: archived.isEmpty
                  ? [
                      ListTile(
                        leading: Icon(Icons.inbox_outlined,
                            color: scheme.onSurfaceVariant),
                        title: Text(
                          '暂无归档习惯',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ]
                  : [
                      for (final habit in archived)
                        Padding(
                          key: ValueKey('archived-swipe-${habit.id}'),
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: SwipeActionTile(
                            expanded: _openSwipeId == habit.id,
                            onExpandedChanged: (open) {
                              setState(() {
                                _openSwipeId = open ? habit.id : null;
                              });
                            },
                            actions: [
                              SwipeAction(
                                label: '编辑',
                                icon: Icons.edit_outlined,
                                color: scheme.primary,
                                onTap: () => _editArchived(habit),
                              ),
                              SwipeAction(
                                label: '恢复',
                                icon: Icons.restore,
                                color: Colors.teal,
                                onTap: () => _restoreArchived(habit),
                              ),
                              SwipeAction(
                                label: '删除',
                                icon: Icons.delete_outline,
                                color: scheme.error,
                                onTap: () => _deleteArchived(habit),
                              ),
                            ],
                            child: _archivedRow(context, repo, habit),
                          ),
                        ),
                    ],
            ),
            const SizedBox(height: 20),
            _groupTitle('关于', scheme),
            _card(
              children: [
                ListTile(
                  key: const ValueKey('about-tile'),
                  leading: const Icon(Icons.info_outline),
                  title: const Text('关于至千里'),
                  subtitle: Text('版本 ${_appVersion ?? '—'}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _showAboutDialog,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _groupTitle('提醒通知', scheme),
            _card(
              children: [
                Builder(
                  builder: (context) {
                    final granted = _notificationPermission.isGranted;
                    final statusColor = granted ? Colors.green : Colors.red;
                    return ListTile(
                      key: const ValueKey('open-notification-settings'),
                      leading: Icon(
                        granted
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_off_outlined,
                        color: statusColor,
                      ),
                      title: Text(
                        '系统通知权限设置',
                        style: TextStyle(color: statusColor),
                      ),
                      subtitle: Text(
                        _notificationStatusText(_notificationPermission),
                      ),
                      trailing: Icon(
                        granted ? Icons.check : Icons.close,
                        color: statusColor,
                      ),
                      onTap: _openNotificationSettings,
                    );
                  },
                ),
                const Divider(height: 1, indent: 56),
                Builder(
                  builder: (context) {
                    final granted = _calendarPermission.isGranted;
                    final denied = _calendarPermission.status ==
                        CalendarPermissionStatus.denied;
                    final unknown = _calendarPermission.status ==
                        CalendarPermissionStatus.unknown;
                    final statusColor = granted
                        ? Colors.green
                        : denied
                            ? Colors.red
                            : unknown
                                ? Colors.red
                                : scheme.onSurfaceVariant;
                    return ListTile(
                      key: const ValueKey('request-calendar-permission'),
                      leading: Icon(
                        granted
                            ? Icons.calendar_month_outlined
                            : Icons.calendar_today_outlined,
                        color: statusColor,
                      ),
                      title: Text(
                        '日历提醒权限',
                        style: TextStyle(color: statusColor),
                      ),
                      subtitle: Text(
                        _calendarStatusText(_calendarPermission),
                      ),
                      trailing: granted
                          ? const Icon(Icons.check, color: Colors.green)
                          : const Icon(Icons.chevron_right),
                      onTap: granted
                          ? _openCalendarSettings
                          : _requestCalendarPermission,
                    );
                  },
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  key: const ValueKey('send-test-notification'),
                  leading: const Icon(Icons.send_outlined),
                  title: const Text('发送测试通知'),
                  subtitle: const Text('按声音类型验证通知显示与点击'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _showTestNotificationOptions,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _archivedRow(
    BuildContext context,
    HabitRepository repo,
    Habit habit,
  ) {
    String categoryName = habit.timePeriod != null
        ? habitTimePeriodLabel(habit.timePeriod)
        : '未分类';
    if (habit.timePeriod == null) {
      for (final category in repo.activeCategories) {
        if (category.id == habit.categoryId) {
          categoryName = category.name;
          break;
        }
      }
    }
    return Material(
      color: Colors.white,
      child: ListTile(
        leading: Icon(habit.icon, color: habit.color),
        title: Text(habit.name),
        subtitle: Text('$categoryName · ${habit.scheduleLabel}'),
        trailing: TextButton(
          onPressed: () => _restoreArchived(habit),
          child: const Text('恢复'),
        ),
        onTap: () {
          if (_openSwipeId != null) {
            setState(() => _openSwipeId = null);
            return;
          }
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => HistoryPage(habitId: habit.id),
            ),
          );
        },
        onLongPress: () {
          setState(() => _openSwipeId = null);
          _showArchivedActions(context, habit);
        },
      ),
    );
  }

  void _showArchivedActions(BuildContext context, Habit habit) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑'),
              onTap: () {
                Navigator.pop(sheetContext);
                _editArchived(habit);
              },
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('恢复'),
              onTap: () {
                Navigator.pop(sheetContext);
                _restoreArchived(habit);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              title: Text(
                '删除',
                style: TextStyle(
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _deleteArchived(habit);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editArchived(Habit habit) async {
    setState(() => _openSwipeId = null);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => HabitEditPage(habit: habit)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _restoreArchived(Habit habit) async {
    final repo = context.read<HabitRepository>();
    await repo.archiveHabit(habit.id, archived: false);
    if (!mounted) return;
    setState(() => _openSwipeId = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已恢复')),
    );
  }

  Future<void> _deleteArchived(Habit habit) async {
    final confirmed = await confirmDeleteHabit(context, habit);
    if (!confirmed || !mounted) return;
    await context.read<HabitRepository>().deleteHabit(habit.id);
    if (!mounted) return;
    setState(() => _openSwipeId = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已删除')),
    );
  }

  Widget _groupTitle(String text, ColorScheme scheme) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
      );

  Widget _card({required List<Widget> children}) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      );

  Future<void> _showExport(BuildContext context, HabitRepository repo) async {
    final data = await repo.exportBackup();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导出备份'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '备份格式 $_backupVersion（包含分类、打卡日志、周期设置）。旧版本应用无法导入 $_backupVersion 备份。',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              const Text('可保存为文本文件，或复制下面的文本；在新设备“导入备份”即可恢复。'),
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F0F7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      data,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: data));
              if (!context.mounted) return;
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已复制备份文本')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('复制'),
          ),
          FilledButton.icon(
            key: const ValueKey('save-backup-file'),
            style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
            onPressed: () async {
              try {
                final fileName = _backupFileName();
                final saved =
                    await _backupFiles.saveBackupFile(data, fileName: fileName);
                if (!context.mounted) return;
                if (saved == null) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('备份文件已保存：$saved')),
                );
              } catch (_) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('保存备份文件失败，请重试')),
                );
              }
            },
            icon: const Icon(Icons.save_alt),
            label: const Text('保存到文件'),
          ),
        ],
      ),
    );
  }

  String _backupFileName() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'zhiqianli-backup-${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}.json';
  }

  Future<void> _showImport(BuildContext context, HabitRepository repo) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入备份'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '支持 $_supportedBackupVersions 备份；导入前会先校验，校验通过后覆盖当前全部数据。',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              const Text('选择之前导出的备份文件，或粘贴备份文本；导入后将覆盖当前全部数据。'),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const ValueKey('pick-backup-file'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 44),
                ),
                onPressed: () async {
                  try {
                    final picked = await _backupFiles.pickBackupFile();
                    if (!dialogContext.mounted) return;
                    if (picked == null) return;
                    Navigator.pop(dialogContext, picked.text.trim());
                  } catch (_) {
                    if (!dialogContext.mounted) return;
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('无法读取备份文件，请确认文件是导出的备份文本'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('选择备份文件'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText: '{"version":${BackupCodec.currentVersion},"data":...}',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('导入'),
          ),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    try {
      // 预检与恢复使用同一输入变量，不二次读取、不改写。
      final preview = repo.previewBackup(text);
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(preview.isEmpty ? '确认清空数据？' : '确认导入备份？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (preview.isEmpty) ...[
                const Text('该备份不包含任何习惯、打卡记录或分类，继续导入将清空当前全部数据。'),
              ] else ...[
                const Text('导入将覆盖当前全部数据，且不可撤销。'),
              ],
              const SizedBox(height: 12),
              Text('版本：v${preview.version}'),
              const SizedBox(height: 4),
              Text('习惯数：${preview.habitCount}'),
              const SizedBox(height: 4),
              Text('打卡数：${preview.checkInCount}'),
              const SizedBox(height: 4),
              Text('分类数：${preview.categoryCount}'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(preview.isEmpty ? '继续导入' : '确认导入'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await repo.restoreFromBackup(text, allowEmpty: preview.isEmpty);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入成功')),
      );
    } on FormatException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入失败：备份文本格式不正确')),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('导入失败：数据写入异常，原数据保持不变')),
      );
    }
  }
}
