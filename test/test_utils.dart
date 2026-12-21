import 'dart:io';

import 'package:daily_habit/db/app_database.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:daily_habit/storage/legacy_prefs.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

var _counter = 0;

/// 每个测试使用独立临时数据库文件，避免互不干扰的测试共享同一内存库。
Future<AppDatabase> openTestDatabase() async {
  sqfliteFfiInit();
  final dir = await Directory.systemTemp.createTemp('daily_habit_test_');
  final file = p.join(dir.path, 'test_${_counter++}.db');
  return AppDatabase.openAt(file, factory: databaseFactoryFfi);
}

/// 测试用内存 SQLite：不触碰真实文件与 SharedPreferences。
Future<HabitRepository> openTestRepository({String? legacyRaw}) async {
  final db = await openTestDatabase();
  final repo = HabitRepository(db, legacy: FakeLegacyPrefs(legacyRaw));
  await repo.load();
  return repo;
}


class FakeLegacyPrefs implements LegacyPrefs {
  FakeLegacyPrefs(this.raw);
  final String? raw;
  bool readCalled = false;

  @override
  Future<String?> readLegacyRaw() async {
    readCalled = true;
    return raw;
  }
}
