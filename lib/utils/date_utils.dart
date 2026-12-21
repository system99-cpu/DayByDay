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

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

const List<String> kWeekdayNames = ['一', '二', '三', '四', '五', '六', '日'];

String monthTitle(DateTime month) => '${month.year}年${month.month}月';

/// 返回某月第一天到当月最后一天。
List<DateTime> daysOfMonth(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  return [for (var i = 1; i <= last.day; i++) DateTime(first.year, first.month, i)];
}
