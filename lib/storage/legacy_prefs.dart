import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 旧版 SharedPreferences 备份信封（v1），只用于读取历史数据与迁移；
/// 新数据一律写入 SQLite。
class HabitBackupV1 {
  final int version;
  final Map<String, dynamic> data;

  const HabitBackupV1({required this.version, required this.data});

  static const legacyKey = 'daily_habit_data_v1';

  factory HabitBackupV1.fromJsonString(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final inner = decoded['data'];
    return HabitBackupV1(
      version: decoded['version'] as int? ?? 1,
      data: inner is Map<String, dynamic> ? inner : decoded,
    );
  }

  String get raw => jsonEncode({'version': version, 'data': data});
}

/// 只读旧 key，用于一次性迁移。
class LegacyPrefs {
  Future<String?> readLegacyRaw() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(HabitBackupV1.legacyKey);
  }
}
