import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// 本地 SQLite 数据库。schema 版本与建表语句集中在这里，
/// 迁移设计见 docs/db-schema.md。
class AppDatabase {
  AppDatabase(this.db);

  final Database db;

  static const int version = 1;
  static const String fileName = 'daily_habit.db';

  /// 打开应用私有目录下的数据库（首次创建时建表）。
  static Future<AppDatabase> openDefault() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, fileName);
    return openAt(path);
  }

  /// 指定路径打开（便于测试与迁移验证）。
  ///
  /// [factory] 为空时使用 sqflite 默认工厂；测试可传入 FFI 内存库工厂，
  /// 生产环境不感知。
  static Future<AppDatabase> openAt(
    String path, {
    DatabaseFactory? factory,
  }) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, v) async {
          final batch = db.batch();
          for (final sql in _createStatements) {
            batch.execute(sql);
          }
          await batch.commit(noResult: true);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          // 当前仅 v1；后续 schema 升级在此按版本递增迁移，
          // 迁移步骤必须幂等并在事务内完成。
        },
      ),
    );
    return AppDatabase(db);
  }

  Future<void> close() => db.close();

  static const List<String> _createStatements = [
    '''
    CREATE TABLE habits (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      icon_code_point INTEGER NOT NULL,
      color_value INTEGER NOT NULL,
      weekdays TEXT NOT NULL,
      reminder TEXT NOT NULL DEFAULT '',
      note TEXT NOT NULL DEFAULT '',
      archived INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      rev INTEGER NOT NULL DEFAULT 1,
      dirty INTEGER NOT NULL DEFAULT 1,
      deleted_at INTEGER
    )
    ''',
    'CREATE INDEX idx_habits_deleted_at ON habits (deleted_at)',
    '''
    CREATE TABLE check_ins (
      id TEXT PRIMARY KEY,
      habit_id TEXT NOT NULL,
      date TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      rev INTEGER NOT NULL DEFAULT 1,
      dirty INTEGER NOT NULL DEFAULT 1,
      deleted_at INTEGER,
      UNIQUE (habit_id, date)
    )
    ''',
    'CREATE INDEX idx_check_ins_habit_id ON check_ins (habit_id)',
    '''
    CREATE TABLE meta (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
    ''',
  ];
}
