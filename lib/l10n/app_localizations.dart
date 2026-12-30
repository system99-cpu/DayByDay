import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
/// 应用语言选项：跟随系统 / 中文 / English。
enum AppLanguage { system, zh, en }

const String kAppLanguageKey = 'app_language';

/// 当前生效的语言代码：'zh' 或 'en'。默认中文，保证未加载设置前与旧行为一致。
String activeLanguageCode = 'zh';

/// 语言控制器：读写本地设置，并驱动界面重建。
class LocaleController extends ChangeNotifier {
  LocaleController._();

  static final LocaleController instance = LocaleController._();

  AppLanguage _language = AppLanguage.zh;
  String _languageCode = 'zh';

  AppLanguage get language => _language;
  String get languageCode => _languageCode;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kAppLanguageKey);
      _language = AppLanguage.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => AppLanguage.system,
      );
    } catch (_) {
      _language = AppLanguage.system;
    }
    _updateResolved();
    notifyListeners();
  }

  Future<void> setLanguage(AppLanguage language) async {
    _language = language;
    _updateResolved();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kAppLanguageKey, language.name);
    } catch (_) {
      // 持久化失败时当前会话仍然生效。
    }
  }

  void refreshSystemLocale() {
    if (_language == AppLanguage.system) {
      _updateResolved();
      notifyListeners();
    }
  }

  void _updateResolved() {
    switch (_language) {
      case AppLanguage.zh:
        _languageCode = 'zh';
        break;
      case AppLanguage.en:
        _languageCode = 'en';
        break;
      case AppLanguage.system:
        String code;
        try {
          code = WidgetsBinding.instance.platformDispatcher.locale.languageCode
              .toLowerCase();
        } catch (_) {
          code = ui.PlatformDispatcher.instance.locale.languageCode
              .toLowerCase();
        }
        _languageCode = code == 'en' ? 'en' : 'zh';
        break;
    }
    activeLanguageCode = _languageCode;
  }

  /// MaterialApp 使用的 locale；跟随系统时返回 null。
  Locale? get materialLocale {
    switch (_language) {
      case AppLanguage.system:
        return null;
      case AppLanguage.zh:
        return const Locale('zh');
      case AppLanguage.en:
        return const Locale('en');
    }
  }
}

/// 把中文界面文案翻译为当前语言；无对应翻译时原样返回。
String tr(String zh) => _translate(zh);

/// 递归翻译组合文案中的子片段（供模式规则复用）。
String _translate(String zh) {
  if (activeLanguageCode == 'zh') return zh;
  final direct = _en[zh];
  if (direct != null) return direct;
  for (final rule in _patternRules) {
    final match = rule.$1.firstMatch(zh);
    if (match != null) return rule.$2(match);
  }
  return zh;
}

const List<String> _enMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const Map<String, String> _zhWeekdays = {
  '一': 'Mon',
  '二': 'Tue',
  '三': 'Wed',
  '四': 'Thu',
  '五': 'Fri',
  '六': 'Sat',
  '日': 'Sun',
};

String _monthDay(String month, String day) {
  final m = int.tryParse(month);
  if (m == null || m < 1 || m > 12) return '$month/$day';
  return '${_enMonths[m - 1]} $day';
}

String _weekday(String zh) => _zhWeekdays[zh] ?? zh;

String _mapWeekdays(String text) =>
    text.split('、').map((c) => _weekday(c.trim())).join(', ');

final List<(RegExp, String Function(RegExpMatch))> _patternRules = [
  (
    RegExp(r'^至千里 · 版本 (.+) · 本地存储 · 数据仅保存在本机\n备份格式 (.+) · 数据库结构 (.+)$'),
    (m) =>
        'Zhiqianli · Version ${m[1]} · Local storage · Data stays on this device\n'
        'Backup format ${m[2]} · Database schema ${m[3]}',
  ),
  (
    RegExp(r'^备份格式 (.+)（包含分类、打卡日志、周期设置）。旧版本应用无法导入 (.+) 备份。$'),
    (m) =>
        'Backup format ${m[1]} (includes categories, check-in logs and schedules). '
        'Older app versions cannot import ${m[2]} backups.',
  ),
  (
    RegExp(r'^备份格式 (.+) · 数据库结构 (.+)$'),
    (m) => 'Backup format ${m[1]} · Database schema ${m[2]}',
  ),
  (
    RegExp(r'^保存或复制全部数据的备份文本（格式 (.+)）$'),
    (m) => 'Save or copy all data as backup text (format ${m[1]})',
  ),
  (
    RegExp(r'^选择备份文件或粘贴文本覆盖当前数据（支持 (.+)）$'),
    (m) =>
        'Choose a backup file or paste text to replace current data (supports ${m[1]})',
  ),
  (
    RegExp(r'^支持 (.+) 备份；导入前会先校验，校验通过后覆盖当前全部数据。$'),
    (m) =>
        'Supports ${m[1]} backups. The backup is checked first; '
        'a valid backup replaces all current data.',
  ),
  (
    RegExp(r'^无法确认通知权限状态(.*?)。请在系统设置中检查“至千里”的通知权限。$'),
    (m) {
      final detail = m[1]!.replaceFirst('：', '').trim();
      return 'Cannot confirm notification permission status'
          '${detail.isEmpty ? '' : ': ${_translate(detail)}'}. '
          'Check the notification permission for Zhiqianli in system settings.';
    },
  ),
  (
    RegExp(r'^测试通知发送失败：(.+)$'),
    (m) => 'Failed to send test notification: ${_translate(m[1]!)}',
  ),
  (
    RegExp(r'^该分类下的 (\d+) 个习惯将回到「未分类」，打卡记录不受影响。$'),
    (m) =>
        'The ${m[1]} habit(s) in this category will move to "Uncategorized". '
        'Check-in records are not affected.',
  ),
  (
    RegExp(r'^删除分类「(.+)」？$'),
    (m) => 'Delete category "${m[1]}"?',
  ),
  (
    RegExp(r'^永久删除「(.+)」？$'),
    (m) => 'Permanently delete "${m[1]}"?',
  ),
  (
    RegExp(r'^此操作不可恢复。确定永久删除「(.+)」？$'),
    (m) => 'This cannot be undone. Permanently delete "${m[1]}"?',
  ),
  (
    RegExp(r'^此操作不可在界面撤销。确定删除「(.+)」？$'),
    (m) => 'This cannot be undone in the app. Delete "${m[1]}"?',
  ),
  (
    RegExp(r'^删除「(.+)」？$'),
    (m) => 'Delete "${m[1]}"?',
  ),
  (
    RegExp(r'^已归档「(.+)」，可在 设置 → 已归档习惯 中恢复$'),
    (m) =>
        'Archived "${m[1]}". You can restore it in Settings → Archived habits.',
  ),
  (
    RegExp(r'^已归档「(.+)」$'),
    (m) => 'Archived "${m[1]}"',
  ),
  (
    RegExp(r'^今日提醒：(.+)$'),
    (m) => 'Reminder: ${m[1]}',
  ),
  (
    RegExp(r'^已完成：(.+)$'),
    (m) => 'Completed: ${m[1]}',
  ),
  (
    RegExp(r'^撤销 (\d+)月(\d+)日 的打卡？$'),
    (m) => 'Undo the check-in for ${_monthDay(m[1]!, m[2]!)}?',
  ),
  (
    RegExp(r'^从 (.+) 起，每 (.+) 天一次；不设结束日期$'),
    (m) => 'Every ${m[2]} days starting ${m[1]}; no end date',
  ),
  (
    RegExp(r'^从 (.+) 起，每 (.+) 天一次；至 (.+) 结束$'),
    (m) => 'Every ${m[2]} days starting ${m[1]}; until ${m[3]}',
  ),
  (
    RegExp(r'^开始日期：(.+)$'),
    (m) => 'Start date: ${_translate(m[1]!)}',
  ),
  (
    RegExp(r'^结束日期：(.+)$'),
    (m) => 'End date: ${_translate(m[1]!)}',
  ),
  (
    RegExp(r'^生效日期：(.+)$'),
    (m) => 'Effective date: ${_translate(m[1]!)}',
  ),
  (
    RegExp(r'^共 (\d+) 个图标可选$'),
    (m) => '${m[1]} icons available',
  ),
  (
    RegExp(r'^(\d+)月(\d+)日 周([一二三四五六日])$'),
    (m) => '${_monthDay(m[1]!, m[2]!)}, ${_weekday(m[3]!)}',
  ),
  (
    RegExp(r'^今天 · (\d+)月(\d+)日 周([一二三四五六日])$'),
    (m) => 'Today · ${_monthDay(m[1]!, m[2]!)}, ${_weekday(m[3]!)}',
  ),
  (
    RegExp(r'^今天 · (\d+)月(\d+)日$'),
    (m) => 'Today · ${_monthDay(m[1]!, m[2]!)}',
  ),
  (
    RegExp(r'^(\d{4})年(\d+)月(\d+)日 周([一二三四五六日])$'),
    (m) {
      final day = _monthDay(m[2]!, m[3]!);
      return '$day, ${m[1]} (${_weekday(m[4]!)})';
    },
  ),
  (
    RegExp(r'^(\d{4})年(\d+)月$'),
    (m) {
      final month = int.tryParse(m[2]!);
      final name = month == null || month < 1 || month > 12
          ? m[2]!
          : _enMonths[month - 1];
      return '$name ${m[1]}';
    },
  ),
  (
    RegExp(r'^(\d+)月(\d+)日$'),
    (m) => _monthDay(m[1]!, m[2]!),
  ),
  (
    RegExp(r'^(.+) · 完成 (\d{2}:\d{2})$'),
    (m) => '${_translate(m[1]!)} · Done ${m[2]}',
  ),
  (
    RegExp(r'^(.+) · 周([一二三四五六日])$'),
    (m) => '${m[1]} · ${_weekday(m[2]!)}',
  ),
  (
    RegExp(r'^已完成 (\d+) / (\d+)$'),
    (m) => 'Completed ${m[1]} / ${m[2]}',
  ),
  (
    RegExp(r'^连续 (\d+) 天$'),
    (m) => 'Streak: ${m[1]} days',
  ),
  (
    RegExp(r'^最长 (\d+) 天$'),
    (m) => 'Best: ${m[1]} days',
  ),
  (
    RegExp(r'^已归档习惯（(\d+)）$'),
    (m) => 'Archived habits (${m[1]})',
  ),
  (
    RegExp(r'^版本：v(.+)$'),
    (m) => 'Version: v${m[1]}',
  ),
  (
    RegExp(r'^备份文件已保存：(.+)$'),
    (m) => 'Backup file saved: ${m[1]}',
  ),
  (
    RegExp(r'^习惯数：(\d+)$'),
    (m) => 'Habits: ${m[1]}',
  ),
  (
    RegExp(r'^打卡数：(\d+)$'),
    (m) => 'Check-ins: ${m[1]}',
  ),
  (
    RegExp(r'^分类数：(\d+)$'),
    (m) => 'Categories: ${m[1]}',
  ),
  (
    RegExp(r'^完成时间 (.+)$'),
    (m) => 'Completed at ${m[1]}',
  ),
  (
    RegExp(r'^完成 (\d{2}:\d{2})$'),
    (m) => 'Done ${m[1]}',
  ),
  (
    RegExp(r'^删除于 (.+)$'),
    (m) => 'Deleted at ${m[1]}',
  ),
  (
    RegExp(r'^/ (\d+) 次$'),
    (m) => '/ ${m[1]} check-ins',
  ),
  (
    RegExp(r'^(\d+) 次$'),
    (m) => m[1] == '1' ? '1 time' : '${m[1]} times',
  ),
  (
    RegExp(r'^(\d+) 个习惯$'),
    (m) => m[1] == '1' ? '1 habit' : '${m[1]} habits',
  ),
  (
    RegExp(r'^(\d+)次$'),
    (m) => '${m[1]}×',
  ),
  (
    RegExp(r'^每隔 (\d+) 天 · 至 (.+)$'),
    (m) => 'Every ${m[1]} days · until ${m[2]}',
  ),
  (
    RegExp(r'^每隔 (\d+) 天$'),
    (m) => 'Every ${m[1]} days',
  ),
  (
    RegExp(r'^每周(.+)$'),
    (m) => 'Every ${_mapWeekdays(m[1]!)}',
  ),
  (
    RegExp(r'^(.+) · (\d+)$'),
    (m) => '${tr(m[1]!)} · ${m[2]}',
  ),
  (
    RegExp(r'^完成 (\d+)/(\d+)$'),
    (m) => 'Done ${m[1]}/${m[2]}',
  ),
  (
    RegExp(r'^版本 (.+)$'),
    (m) => 'Version ${m[1]}',
  ),
  (
    RegExp(r'^至千里：(.+)$'),
    (m) => 'Zhiqianli: ${m[1]}',
  ),
  (
    RegExp(r'^旧数据仍保留，但尚未迁入当前数据库：(.+)$'),
    (m) => 'Old data is kept but not yet migrated to the current database: ${_translate(m[1]!)}',
  ),
  (
    RegExp(r'^旧版备份解析异常: (.+)$'),
    (m) => 'Legacy backup parse error: ${_translate(m[1]!)}',
  ),
  (
    RegExp(r'^「(.+)」已归档$'),
    (m) => 'Archived "${m[1]}"',
  ),
  (
    RegExp(r'^([^·]+) · (.+)$'),
    (m) => '${_translate(m[1]!)} · ${_translate(m[2]!)}',
  ),
];


const Map<String, String> _en = {
  '至千里': 'Zhiqianli',
  '数据升级失败，原数据未改动。请重试或联系支持。':
      'Data upgrade failed. Your original data is unchanged. Please try again or contact support.',
  '重试': 'Retry',
  '打卡日历': 'Check-in Calendar',
  '本月完成': 'Completed this month',
  '应打卡': 'Scheduled',
  '完成率': 'Completion rate',
  '这一天没有安排习惯': 'No habits scheduled for this day',
  '习惯分类': 'Habit Categories',
  '新建分类': 'New Category',
  '拖动右侧把手调整顺序；删除分类不会删除习惯，习惯会回到「未分类」。':
      'Drag the handle on the right to reorder. Deleting a category does not delete habits; they move to "Uncategorized".',
  '还没有分类。新建分类后，可以在今日页按分类筛选习惯。':
      'No categories yet. Create a category to filter habits on the Today page.',
  '排序保存失败，请重试': 'Failed to save the order. Please try again.',
  '编辑分类': 'Edit Category',
  '删除分类': 'Delete Category',
  '取消': 'Cancel',
  '删除': 'Delete',
  '删除失败，请重试': 'Delete failed. Please try again.',
  '保存失败，请重试': 'Save failed. Please try again.',
  '分类名称': 'Category name',
  '保存': 'Save',
  '每天一小步，也是在前进。': 'A small step every day is still progress.',
  '编辑习惯': 'Edit Habit',
  '新习惯': 'New Habit',
  '外观': 'Appearance',
  '图标': 'Icon',
  '颜色': 'Color',
  '基本信息': 'Basic Info',
  '习惯名称': 'Habit name',
  '例如：早起、喝水、阅读': 'e.g. Wake up early, Drink water, Read',
  '分类': 'Category',
  '时间段属于分类之一；设置后待完成页会按时间从早到晚排列，填写提醒时间后以最早的提醒时间为准（早 06:00、中 12:00、晚 18:00）。':
      'A time period is a kind of category. The To Do page then sorts by time, earliest first. If a reminder time is set, the earliest reminder time is used (morning 06:00, noon 12:00, evening 18:00).',
  '计划': 'Schedule',
  '频率': 'Frequency',
  '每天': 'Every day',
  '工作日': 'Weekdays',
  '周末': 'Weekends',
  '每日目标次数': 'Daily target count',
  '每次打卡固定 +1': 'Each check-in adds 1',
  '未来生效，不影响当前目标':
      'Takes effect in the future; does not change the current target',
  '当天生效': 'Takes effect today',
  '提醒': 'Reminders',
  '未设置提醒时间': 'No reminder time set',
  '添加提醒时间': 'Add reminder time',
  '提醒提示音': 'Reminder sound',
  '系统默认': 'System default',
  '试听': 'Preview',
  '选择': 'Choose',
  '系统默认、静音与指定声音可明确区分；试听不会创建提醒。':
      'System default, mute and a custom sound are clearly distinguished. Previewing does not create a reminder.',
  '打卡体验': 'Check-in Experience',
  '打卡前详情': 'Pre-check-in details',
  '打卡前显示详情': 'Show details before check-in',
  '打卡前会先展示这段内容，确认后再完成打卡':
      'Shown before check-in; confirm to complete it',
  '详情内容': 'Details',
  '打卡后日志': 'Post-check-in note',
  '打卡完成后填写日志': 'Write a note after check-in',
  '打卡成功后会弹出日志输入框，可跳过':
      'A note box appears after check-in and can be skipped',
  '鼓励语': 'Encouragement',
  '显示鼓励语': 'Show encouragement',
  '打卡成功、已完成卡片和完成详情时显示':
      'Shown on check-in, completed cards and completion details',
  '鼓励语（必填）': 'Encouragement (required)',
  '备注': 'Note',
  '备注（可选）': 'Note (optional)',
  '提醒自己为什么要坚持': 'Remind yourself why you keep going',
  '历史打卡': 'Check-in history',
  '归档': 'Archive',
  '创建习惯': 'Create Habit',
  '习惯名称预览': 'Habit name preview',
  '未选择日期': 'No days selected',
  '按星期': 'By weekday',
  '每隔 N 天': 'Every N days',
  '每隔': 'Every',
  '天': 'days',
  '减少一天': 'Decrease by one day',
  '增加一天': 'Increase by one day',
  '清除结束日期': 'Clear end date',
  '请选择开始日期': 'Please select a start date',
  '选择开始日期': 'Select start date',
  '选择结束日期': 'Select end date',
  '选择生效日期': 'Select effective date',
  '设置时间': 'Set time',
  '系统默认通知声音': 'System default notification sound',
  '静音（不播放声音）': 'Mute (no sound)',
  '静音不会播放声音': 'Mute will not play any sound',
  '声音不可用，已保留当前设置': 'Sound unavailable. Current setting kept.',
  '试听失败，声音可能已失效': 'Preview failed. The sound may be invalid.',
  '请填写习惯名称': 'Please enter a habit name',
  '至少选择一天': 'Select at least one day',
  '周期天数需在 2–365 之间；每天请选择按星期':
      'Interval must be between 2 and 365 days. Choose weekdays for daily habits.',
  '结束日期不正确': 'Invalid end date',
  '结束日期不能早于开始日期': 'End date cannot be earlier than start date',
  '每日目标次数需在 1–99 之间': 'Daily target must be between 1 and 99',
  '开启鼓励语时必须填写内容':
      'Enter encouragement text when encouragement is enabled',
  '开启打卡前详情时必须填写内容':
      'Enter details when pre-check-in details are enabled',
  '周期已更新；历史打卡已保留，完成率与连续天数将按新周期重新计算。':
      'Schedule updated. Check-in history is kept; completion rate and streaks are recalculated for the new schedule.',
  '撤销': 'Undo',
  '未分类': 'Uncategorized',
  '时间段': 'Time period',
  '管理分类': 'Manage categories',
  '更换图标': 'Change icon',
  '选择图标': 'Select icon',
  '关闭': 'Close',
  '预览': 'Preview',
  '历史记录': 'History',
  '还没有打卡记录': 'No check-in records yet',
  '已归档': 'Archived',
  '无日志': 'No note',
  '未来日期不能打卡': 'Cannot check in on a future date',
  '确认打卡': 'Confirm Check-in',
  '打卡失败，请重试': 'Check-in failed. Please try again.',
  '今日已打卡': 'Already checked in today',
  '已删除，可在「已删除」中恢复': 'Deleted. You can restore it from "Deleted".',
  '已恢复': 'Restored',
  '恢复失败，请重试': 'Restore failed. Please try again.',
  '永久删除后无法恢复，关联打卡记录与日志也将一并删除。':
      'Permanent deletion cannot be undone. Related check-in records and notes will also be deleted.',
  '继续删除': 'Continue',
  '再次确认删除': 'Confirm Deletion Again',
  '返回': 'Back',
  '确认删除': 'Delete',
  '已永久删除': 'Permanently deleted',
  '编辑': 'Edit',
  '选择日期': 'Select date',
  '已显示已完成习惯': 'Completed habits shown',
  '已隐藏已完成习惯': 'Completed habits hidden',
  '待完成': 'To Do',
  '全部': 'All',
  '已完成': 'Completed',
  '已删除': 'Deleted',
  '回收站为空': 'Trash is empty',
  '恢复': 'Restore',
  '永久删除': 'Delete Permanently',
  '隐藏已完成': 'Hide completed',
  '显示已完成': 'Show completed',
  '查看已完成': 'View completed',
  '今天还没有安排习惯': 'No habits scheduled for today',
  '每天打卡，积累连续天数。点击下方按钮创建习惯。':
      'Check in every day to build a streak. Tap the button below to create a habit.',
  '今天的习惯都完成了': "All of today's habits are done",
  '新增习惯': 'New Habit',
  '今日': 'Today',
  '日历': 'Calendar',
  '统计': 'Stats',
  '设置': 'Settings',
  '完成下面的打卡': 'Complete the check-in below',
  '打卡前': 'Before Check-in',
  '完成打卡': 'Complete Check-in',
  '无法打开系统通知设置': 'Cannot open system notification settings',
  '已允许显示提醒通知': 'Reminder notifications allowed',
  '尚未允许显示提醒通知，点击前往系统设置开启':
      'Reminder notifications not allowed. Tap to enable in system settings.',
  '系统通知已关闭，点击前往系统设置开启':
      'System notifications are off. Tap to enable in system settings.',
  '无法获取通知权限状态': 'Cannot read notification permission status',
  '系统默认声音': 'System default sound',
  '使用系统默认通知声音': 'Use the system default notification sound',
  '静音': 'Mute',
  '只显示通知，不发出声音': 'Show the notification without sound',
  '自定义声音': 'Custom sound',
  '选择系统通知铃声后发送': 'Choose a system ringtone, then send',
  '取消测试通知': 'Cancel test notification',
  '已取消测试通知': 'Test notification canceled',
  '取消失败': 'Cancel failed',
  '测试习惯': 'Test Habit',
  '到时间打卡了': 'Time to check in',
  '测试通知已发送（自定义声音不可用，已使用系统默认声音）':
      'Test notification sent (custom sound unavailable; used system default)',
  '测试通知已发送': 'Test notification sent',
  '通知权限未开启，无法显示通知':
      'Notification permission is off. Cannot show notification.',
  '习惯': 'Habits',
  '管理分类与拖动排序': 'Manage categories and reorder them',
  '打卡成功音效': 'Check-in sound',
  '开启后，打卡成功时播放一段短提示音':
      'Play a short sound when a check-in succeeds',
  '提示音': 'Sound',
  '选择提示音': 'Choose Sound',
  '经典': 'Classic',
  '简短双音，默认提示音': 'Short two-tone sound, the default',
  '清脆': 'Chime',
  '明亮的铃声': 'Bright bell',
  '柔和': 'Soft',
  '低柔的双音': 'Gentle low two-tone sound',
  '上扬': 'Rising',
  '三连上行音': 'Three rising notes',
  '试听失败，请重试': 'Preview failed. Please try again.',
  '关于至千里': 'About Zhiqianli',
  '设置失败，请重试': 'Setting failed. Please try again.',
  '数据备份': 'Data Backup',
  '导出备份': 'Export Backup',
  '导入备份': 'Import Backup',
  '暂无归档习惯': 'No archived habits',
  '关于': 'About',
  '提醒通知': 'Reminder Notifications',
  '系统通知权限设置': 'System Notification Permission',
  '精确闹钟权限设置': 'Exact Alarm Permission',
  '已允许精确闹钟，提醒可准时触发':
      'Exact alarms allowed. Reminders can fire on time.',
  '未开启精确闹钟权限，提醒可能延迟，点击前往系统设置开启':
      'Exact alarm permission is off. Reminders may be late. Tap to open system settings.',
  '当前系统不需要精确闹钟权限': 'This system does not need exact alarm permission',
  '无法获取精确闹钟权限状态': 'Cannot read exact alarm permission status',
  '无法打开精确闹钟设置': 'Cannot open exact alarm settings',
  '精确闹钟权限未开启': 'Exact alarm permission is off',
  '未开启精确闹钟权限时，定时提醒可能延迟。请在系统设置中允许“至千里”设置精确闹钟。':
      'Without exact alarm permission, reminders may be late. Allow exact alarms for the app in system settings.',
  '暂不开启': 'Not now',
  '今日提醒：': 'Reminder: ',
  '未找到对应的习惯': 'Could not find that habit',
  '发送测试通知': 'Send Test Notification',
  '按声音类型验证通知显示与点击':
      'Verify notification display and tap by sound type',
  '可保存为文本文件，或复制下面的文本；在新设备“导入备份”即可恢复。':
      'Save it as a text file, or copy the text below. Use "Import Backup" on a new device to restore.',
  '已复制备份文本': 'Backup text copied',
  '复制': 'Copy',
  '保存到文件': 'Save to File',
  '保存备份文件失败，请重试': 'Failed to save the backup file. Please try again.',
  '选择备份文件': 'Choose Backup File',
  '无法读取备份文件，请确认文件是导出的备份文本':
      'Cannot read the backup file. Make sure it is an exported backup text.',
  '选择之前导出的备份文件，或粘贴备份文本；导入后将覆盖当前全部数据。':
      'Choose a backup file exported earlier, or paste the backup text. Importing replaces all current data.',
  '开发者': 'Developer',
  '风 · 本项目由风开发': 'Feng · This project is developed by Feng',
  '反馈邮箱': 'Feedback Email',
  '微信号': 'WeChat ID',
  '最新版程序及其他程序': 'Latest version and other apps',
  '无法打开链接，请重试': 'Cannot open the link. Please try again.',
  '导入': 'Import',
  '确认清空数据？': 'Clear all data?',
  '确认导入备份？': 'Import backup?',
  '该备份不包含任何习惯、打卡记录或分类，继续导入将清空当前全部数据。':
      'This backup contains no habits, check-in records or categories. Continuing will clear all current data.',
  '导入将覆盖当前全部数据，且不可撤销。':
      'Importing replaces all current data and cannot be undone.',
  '继续导入': 'Continue Import',
  '确认导入': 'Confirm Import',
  '导入成功': 'Import succeeded',
  '导入失败：备份文本格式不正确': 'Import failed: invalid backup text format',
  '导入失败：数据写入异常，原数据保持不变':
      'Import failed: data write error. Original data is unchanged.',
  '本月完成率': 'Completion rate this month',
  '近 14 天完成趋势': '14-Day Completion Trend',
  '习惯表现': 'Habit Performance',
  '还没有习惯，先去首页创建吧。':
      'No habits yet. Create one on the Today page.',
  '最近两周没有需要打卡的日子':
      'No check-in days in the last two weeks',
  '打卡成功': 'Check-in Successful',
  '写点此刻的感受……（可选）':
      'How do you feel right now… (optional)',
  '跳过': 'Skip',
  '撤销失败，请重试': 'Undo failed. Please try again.',
  '打卡日志': 'Check-in Note',
  '编辑日志': 'Edit Note',
  '还没有日志': 'No note yet',
  '撤销打卡': 'Undo Check-in',
  '写点此刻的感受……': 'How do you feel right now…',
  '删除后，该习惯及其打卡记录将不再显示在今日、日历和统计中。':
      'After deletion, this habit and its check-in records will no longer appear in Today, Calendar or Stats.',
  '历史打卡数据仍保留在本机备份里，但无法在应用内恢复。建议优先选择归档。':
      'Check-in history stays in the local backup but cannot be restored in the app. Consider archiving instead.',
  '撤销后该习惯会回到待完成列表。已填写的日志会保留。':
      'After undo, the habit returns to the To Do list. Any note is kept.',
  '提醒功能需要通知权限。如果没有获得这个授权，就无法实现提醒功能。当前未开启通知权限，到点提醒将无法显示。请允许“至千里”发送通知。':
      'Reminders need notification permission. Without this permission, reminders cannot work. Notification permission is currently off, so reminders will not appear. Please allow Zhiqianli to send notifications.',
  '开启通知权限': 'Enable Notifications',
  '不再提示': "Don't remind again",
  '稍后': 'Later',
  '去开启': 'Open Settings',
  '不设置': 'Not set',
  '未设置': 'Not set',
  '早上': 'Morning',
  '中午': 'Noon',
  '晚上': 'Evening',
  '频率异常': 'Invalid schedule',
  '一': 'Mon',
  '二': 'Tue',
  '三': 'Wed',
  '四': 'Thu',
  '五': 'Fri',
  '六': 'Sat',
  '日': 'Sun',
  '健康饮食': 'Healthy Eating',
  '运动放松': 'Exercise & Relax',
  '学习成长': 'Learning & Growth',
  '工作理财': 'Work & Finance',
  '生活日常': 'Daily Life',
  '兴趣情绪': 'Hobbies & Mood',
  // 设置页语言选项
  '语言': 'Language',
  '跟随系统': 'Follow system',
  '使用系统语言设置': 'Use the system language setting',
  'English': 'English',
  // 打卡小红花庆祝
  '太棒了！今日目标全部完成！': "Awesome! You completed today's goal!",
  // 表单校验提示
  '习惯名称不能为空': 'Habit name cannot be empty',
  '习惯名称不能超过 20 个字符': 'Habit name cannot exceed 20 characters',
  '星期设置不正确': 'Invalid weekday setting',
  '周期类型不正确': 'Invalid schedule type',
  '按星期模式下不能设置间隔周期': 'Interval cannot be set in weekday mode',
  '开始日期不正确': 'Invalid start date',
  '打卡前详情不能超过 500 个字符':
      'Pre-check-in details cannot exceed 500 characters',
  '鼓励语不能超过 60 个字符': 'Encouragement cannot exceed 60 characters',
  '时间段不正确': 'Invalid time period',
  '分类名称不能为空': 'Category name cannot be empty',
  '分类名称不能超过 20 个字符': 'Category name cannot exceed 20 characters',
  '分类名称已存在': 'Category name already exists',
  '打卡日志不能超过 500 个字符': 'Note cannot exceed 500 characters',
  '不允许追溯修改过去日期的目标':
      'Changing a past date\'s target is not allowed',
  '备份为空，不包含任何习惯、打卡记录或分类':
      'Backup is empty and contains no habits, check-in records or categories',

  // 全面本地化补充：设置页日历权限、提醒编辑、状态与错误提示
  '全部完成': 'All done',
  '今日完成率': "Today's completion rate",
  '日历提醒权限': 'Calendar reminder permission',
  '需要日历权限才能创建系统提醒':
      'Calendar permission is required to create system reminders',
  '无法打开日历权限设置': 'Cannot open calendar permission settings',
  '已允许日历提醒，系统日历将按时提醒':
      'Calendar reminders allowed. The system calendar will remind you on time.',
  '未允许日历权限，无法创建系统提醒，点击申请':
      'Calendar permission is off. System reminders cannot be created. Tap to request.',
  '无法获取日历权限状态': 'Cannot read calendar permission status',
  '声音重复次数': 'Sound repeat count',
  '提醒开始时间': 'Reminder time',
  '提醒次数（间隔5分钟）': 'Reminder repeats (5 min apart)',
  '系统默认、静音与指定声音可明确区分；试听不会创建提醒。\n通知形式：若选择静音，将不会播放声音，部分手机也不会弹出明显横幅；如需明显提醒，请选择有声音的通知。':
      'System default, mute and a custom sound are clearly distinguished. Previewing does not create a reminder.\nNote: with mute, no sound plays and some phones show no clear banner. Choose a sound notification for a clear reminder.',
  '中文': 'Chinese',
  '至千里提醒': 'Zhiqianli Reminders',
  '选择备份保存位置': 'Choose backup save location',
  '返回为空': 'Empty response',
  '当前平台不支持通知权限查询':
      'Notification permission query is not supported on this platform',
  '当前平台不支持通知权限申请':
      'Notification permission request is not supported on this platform',
  '当前平台不支持通知渠道':
      'Notification channels are not supported on this platform',
  '当前平台不支持通知': 'Notifications are not supported on this platform',
  '当前平台不支持精确闹钟权限查询':
      'Exact alarm permission query is not supported on this platform',
  '当前平台不支持日历权限查询':
      'Calendar permission query is not supported on this platform',
  '当前平台不支持日历权限申请':
      'Calendar permission request is not supported on this platform',
  '当前平台不支持电池优化状态查询':
      'Battery optimization status query is not supported on this platform',
  '无法打开设置': 'Cannot open settings',
  '无法打开电池优化设置': 'Cannot open battery optimization settings',
  '无法打开系统设置': 'Cannot open system settings',
  '同步提醒配置失败': 'Failed to sync reminder settings',
  '已有通知权限申请正在进行': 'A notification permission request is already in progress',
  '已有日历权限申请正在进行': 'A calendar permission request is already in progress',
  '创建通知渠道失败': 'Failed to create the notification channel',
  '显示提醒失败': 'Failed to show the reminder',
  '通知权限未开启': 'Notification permission is off',
  '旧版备份格式不正确': 'Invalid legacy backup format',
  '旧版备份不是有效的数据对象': 'Legacy backup is not a valid data object',
  '习惯 weekdays 为空或含非法值': 'Habit weekdays are empty or invalid',
  '习惯 weekdays 缺失或格式不正确': 'Habit weekdays are missing or invalid',
  '习惯 weekdays 不能为空': 'Habit weekdays cannot be empty',
  '习惯 weekdays 含非法值': 'Habit weekdays contain invalid values',
  '习惯缺少 id': 'Habit is missing an id',
  '打卡记录缺少 habitId 或 date': 'Check-in is missing habitId or date',
  '恢复失败：习惯不存在': 'Restore failed: habit not found',
  '备份格式不正确': 'Invalid backup format',
  '至千里备份': 'zhiqianli-backup',
  '粘贴备份文本': 'Paste backup text',
};
