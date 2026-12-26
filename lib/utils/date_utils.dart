/// 日期工具：统一使用本地时区的自然日，存储键为 `yyyy-MM-dd`。
String dateKey(DateTime day) {
  final m = day.month.toString().padLeft(2, '0');
  final d = day.day.toString().padLeft(2, '0');
  return '${day.year}-$m-$d';
}

DateTime parseDateKey(String key) {
  final parts = key.split('-');
  return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

DateTime dateOnly(DateTime day) => DateTime(day.year, day.month, day.day);

/// 按本地年月日构造 UTC 日期计算正向日历日差（start 当天为 0）。
///
/// 不使用本地时间的毫秒差，避免夏令时或历史时区导致 23/25 小时日。
int daysBetween(DateTime start, DateTime day) {
  final s = DateTime.utc(start.year, start.month, start.day);
  final d = DateTime.utc(day.year, day.month, day.day);
  return d.difference(s).inDays;
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

const List<String> kWeekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

/// 本地日期标签：`12月21日 周一`。
String dayLabel(DateTime day) =>
    '${day.month}月${day.day}日 周${kWeekdayNames[day.weekday - 1]}';

/// 本地时间标签：`HH:mm`（取毫秒时间戳）。
String clockLabel(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final h = d.hour.toString().padLeft(2, '0');
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// 完整本地日期时间标签：`yyyy-MM-dd HH:mm`。
String fullDateTimeLabel(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${dateKey(d)} ${clockLabel(ms)}';
}

String monthTitle(DateTime month) => '${month.year}年${month.month}月';

/// 返回某月第一天到当月最后一天。
List<DateTime> daysOfMonth(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  return [for (var i = 1; i <= last.day; i++) DateTime(first.year, first.month, i)];
}
