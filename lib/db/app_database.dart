import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// 本地 SQLite 数据库。schema 版本与建表语句集中在这里，
/// 迁移设计见 docs/feature-001/FEATURE_001_DATA_MODEL.md。
class AppDatabase {
  AppDatabase(this.db);

  final Database db;

  static const int version = 4;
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
          await db.execute(
            "INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', '4')",
          );
          await db.execute(
            "INSERT OR IGNORE INTO meta (key, value) VALUES ('sound_enabled', '1')",
          );
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          // sqflite 在事务内调用 onUpgrade；任一语句失败即整体回滚。
          if (oldVersion < 2) {
            await migrateToV2(db);
          }
          if (oldVersion < 3) {
            await migrateToV3(db);
          }
          if (oldVersion < 4) {
            await migrateToV4(db);
          }
        },
      ),
    );
    return AppDatabase(db);
  }

  Future<void> close() => db.close();

  /// v1 → v2 迁移步骤（顺序固定）。调用方负责事务边界。
  static Future<void> migrateToV2(DatabaseExecutor db) async {
    for (final sql in _migrateToV2Statements) {
      await db.execute(sql);
    }
  }

  /// v2 → v3 迁移步骤。调用方负责事务边界。
  static Future<void> migrateToV3(DatabaseExecutor db) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    // 1. 重建 check_ins，移除 UNIQUE (habit_id, date)，新增 quantity。
    await db.execute('''
      CREATE TABLE check_ins_new (
        id TEXT PRIMARY KEY,
        habit_id TEXT NOT NULL,
        date TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        rev INTEGER NOT NULL DEFAULT 1,
        dirty INTEGER NOT NULL DEFAULT 1,
        deleted_at INTEGER,
        note TEXT NOT NULL DEFAULT '',
        completed_at INTEGER NOT NULL DEFAULT 0,
        quantity INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      INSERT INTO check_ins_new (
        id, habit_id, date, created_at, updated_at, rev, dirty, deleted_at,
        note, completed_at, quantity
      )
      SELECT id, habit_id, date, created_at, updated_at, rev, dirty, deleted_at,
             note, completed_at, 1
      FROM check_ins
    ''');
    await db.execute('DROP TABLE check_ins');
    await db.execute('ALTER TABLE check_ins_new RENAME TO check_ins');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_check_ins_habit_id ON check_ins (habit_id)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_check_ins_habit_date ON check_ins (habit_id, date)');

    // 2. habits 新增字段。
    await db.execute(
        'ALTER TABLE habits ADD COLUMN daily_target_count INTEGER NOT NULL DEFAULT 1');
    await db.execute(
        "ALTER TABLE habits ADD COLUMN reminder_times TEXT NOT NULL DEFAULT '[]'");
    await db.execute('ALTER TABLE habits ADD COLUMN reminder_sound_uri TEXT');
    await db.execute('ALTER TABLE habits ADD COLUMN reminder_sound_name TEXT');

    // 3. 旧 reminder 转换为 reminder_times。
    final habits = await db.query('habits');
    for (final row in habits) {
      final id = row['id'] as String;
      final reminder = row['reminder'] as String? ?? '';
      final times = reminder.trim().isEmpty
          ? '[]'
          : '[{"time":"$reminder","repeatCount":1}]';
      await db.update(
        'habits',
        {'reminder_times': times},
        where: 'id = ?',
        whereArgs: [id],
      );
    }

    // 4. 目标历史表与唯一索引。
    await db.execute('''
      CREATE TABLE IF NOT EXISTS habit_target_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        habit_id TEXT NOT NULL,
        daily_target_count INTEGER NOT NULL,
        effective_date TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_target_history_habit_date_unique
      ON habit_target_history (habit_id, effective_date)
    ''');

    // 5. 为每个习惯创建初始历史记录（目标 1，生效日期 1970-01-01）。
    for (final row in habits) {
      final id = row['id'] as String;
      await db.insert(
        'habit_target_history',
        {
          'habit_id': id,
          'daily_target_count': 1,
          'effective_date': '1970-01-01',
          'created_at': now,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    // 6. 元数据。
    await db.execute(
        "INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', '3')");
  }

  /// v3 → v4 迁移步骤：新增 habits.time_period（时间段）。调用方负责事务边界。
  static Future<void> migrateToV4(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE habits ADD COLUMN time_period TEXT');
    await db.execute(
        "INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', '4')");
  }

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
      deleted_at INTEGER,
      category_id TEXT,
      schedule_type TEXT NOT NULL DEFAULT 'weekdays',
      interval_days INTEGER,
      start_date TEXT,
      end_date TEXT,
      precheck_enabled INTEGER NOT NULL DEFAULT 0,
      precheck_content TEXT NOT NULL DEFAULT '',
      post_note_enabled INTEGER NOT NULL DEFAULT 0,
      encouragement_enabled INTEGER NOT NULL DEFAULT 0,
      encouragement_text TEXT NOT NULL DEFAULT '',
      daily_target_count INTEGER NOT NULL DEFAULT 1,
      reminder_times TEXT NOT NULL DEFAULT '[]',
      reminder_sound_uri TEXT,
      reminder_sound_name TEXT,
      time_period TEXT
    )
    ''',
    'CREATE INDEX idx_habits_deleted_at ON habits (deleted_at)',
    '''
    CREATE TABLE categories (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      sort_order INTEGER NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      rev INTEGER NOT NULL DEFAULT 1,
      dirty INTEGER NOT NULL DEFAULT 1,
      deleted_at INTEGER
    )
    ''',
    'CREATE INDEX idx_categories_deleted_at ON categories (deleted_at)',
    '''
    CREATE UNIQUE INDEX idx_categories_active_name
      ON categories (name COLLATE NOCASE) WHERE deleted_at IS NULL
    ''',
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
      note TEXT NOT NULL DEFAULT '',
      completed_at INTEGER NOT NULL DEFAULT 0,
      quantity INTEGER NOT NULL DEFAULT 1
    )
    ''',
    'CREATE INDEX idx_check_ins_habit_id ON check_ins (habit_id)',
    'CREATE INDEX idx_check_ins_habit_date ON check_ins (habit_id, date)',
    '''
    CREATE TABLE habit_target_history (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      habit_id TEXT NOT NULL,
      daily_target_count INTEGER NOT NULL,
      effective_date TEXT NOT NULL,
      created_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE UNIQUE INDEX idx_target_history_habit_date_unique
      ON habit_target_history (habit_id, effective_date)
    ''',
    '''
    CREATE TABLE meta (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    )
    ''',
  ];

  static const List<String> _migrateToV2Statements = [
    // 1. 分类表与索引
    '''
    CREATE TABLE IF NOT EXISTS categories (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      sort_order INTEGER NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL,
      rev INTEGER NOT NULL DEFAULT 1,
      dirty INTEGER NOT NULL DEFAULT 1,
      deleted_at INTEGER
    )
    ''',
    'CREATE INDEX IF NOT EXISTS idx_categories_deleted_at ON categories (deleted_at)',
    '''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_categories_active_name
      ON categories (name COLLATE NOCASE) WHERE deleted_at IS NULL
    ''',
    // 2. habits 新增列（每条单独执行）
    'ALTER TABLE habits ADD COLUMN category_id TEXT',
    "ALTER TABLE habits ADD COLUMN schedule_type TEXT NOT NULL DEFAULT 'weekdays'",
    'ALTER TABLE habits ADD COLUMN interval_days INTEGER',
    'ALTER TABLE habits ADD COLUMN start_date TEXT',
    'ALTER TABLE habits ADD COLUMN end_date TEXT',
    'ALTER TABLE habits ADD COLUMN precheck_enabled INTEGER NOT NULL DEFAULT 0',
    "ALTER TABLE habits ADD COLUMN precheck_content TEXT NOT NULL DEFAULT ''",
    'ALTER TABLE habits ADD COLUMN post_note_enabled INTEGER NOT NULL DEFAULT 0',
    'ALTER TABLE habits ADD COLUMN encouragement_enabled INTEGER NOT NULL DEFAULT 0',
    "ALTER TABLE habits ADD COLUMN encouragement_text TEXT NOT NULL DEFAULT ''",
    // 3. check_ins 新增列与回填
    "ALTER TABLE check_ins ADD COLUMN note TEXT NOT NULL DEFAULT ''",
    'ALTER TABLE check_ins ADD COLUMN completed_at INTEGER NOT NULL DEFAULT 0',
    'UPDATE check_ins SET completed_at = created_at WHERE completed_at = 0',
    // 4. 元数据
    "INSERT OR IGNORE INTO meta (key, value) VALUES ('sound_enabled', '1')",
    "INSERT OR REPLACE INTO meta (key, value) VALUES ('schema_version', '2')",
  ];
}
