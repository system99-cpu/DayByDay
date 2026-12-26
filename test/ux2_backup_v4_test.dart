import 'dart:convert';

import 'package:daily_habit/db/backup_codec.dart';
import 'package:daily_habit/db/habit_dao.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter_test/flutter_test.dart';
import 'test_utils.dart';

Map<String, dynamic> _v3Habit({
  String id = 'h1',
  String name = '习惯',
  String reminder = '07:00',
}) =>
    {
      'id': id,
      'name': name,
      'iconCodePoint': 0xe000,
      'colorValue': 0xFF6C8CFF,
      'weekdays': [1, 2, 3, 4, 5, 6, 7],
      'reminder': reminder,
      'note': '旧备注',
      'createdAtMs': 1000,
      'updatedAtMs': 2000,
      'archived': false,
      'rev': 2,
      'dirty': false,
      'deletedAt': null,
      'categoryId': null,
      'scheduleType': 'weekdays',
      'intervalDays': null,
      'startDate': null,
      'endDate': null,
      'precheckEnabled': false,
      'precheckContent': '',
      'postNoteEnabled': false,
      'encouragementEnabled': false,
      'encouragementText': '',
    };

Map<String, dynamic> _v3CheckIn({
  String id = 'c1',
  String habitId = 'h1',
  String date = '2026-12-21',
  Object? note = '日志',
  int? deletedAt,
}) =>
    {
      'id': id,
      'habitId': habitId,
      'date': date,
      'createdAtMs': 1000,
      'completedAtMs': 1000,
      'updatedAtMs': 2000,
      'rev': 1,
      'dirty': false,
      'deletedAt': deletedAt,
      'note': note,
    };

Map<String, dynamic> _v3Category() => {
      'id': 'cat-1',
      'name': '健康',
      'sortOrder': 0,
      'createdAtMs': 1000,
      'updatedAtMs': 2000,
      'rev': 1,
      'dirty': false,
      'deletedAt': null,
    };

String _v3Raw({
  List<Map<String, dynamic>>? habits,
  List<Map<String, dynamic>>? checkIns,
  List<Map<String, dynamic>>? categories,
}) =>
    jsonEncode({
      'version': 3,
      'data': {
        'habits': habits ?? [_v3Habit()],
        'checkIns': checkIns ?? [_v3CheckIn()],
        'categories': categories ?? [_v3Category()],
        'meta': {'deviceId': 'dev'},
      },
    });

void main() {
  group('UX2 backup v3/v4 compatibility', () {
    test('v3 backup imports into v4 schema with reminder preserved', () async {
      final repo = await openTestRepository();
      await repo.restoreFromBackup(_v3Raw());
      final h = repo.activeHabits.first;
      expect(repo.activeHabits.length, 1);
      expect(h.reminder, '07:00');
      expect(h.reminderTimes, '[]');
      expect(h.dailyTargetCount, 1);
      expect(repo.checkInsForDay(h, DateTime(2026, 12, 21)).length, 1);
      await repo.flush();
    });

    test('v3 backup with empty reminder imports reminderTimes as []', () async {
      final raw = _v3Raw(habits: [_v3Habit(reminder: '')]);
      final repo = await openTestRepository();
      await repo.restoreFromBackup(raw);
      final h = repo.activeHabits.single;
      expect(h.reminder, '');
      expect(h.reminderTimes, '[]');
      await repo.flush();
    });

    test('v4 round-trip preserves two active check-ins same day', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      final habit = repo.activeHabits.first;
      await repo.setDailyTarget(habit, 2);
      final h = repo.activeHabits.first;
      await repo.checkIn(h, day);
      await repo.checkIn(h, day);
      await repo.flush();

      final raw = await repo.exportBackup();

      final db2 = await openTestDatabase();
      final repo2 = HabitRepository(db2, legacy: FakeLegacyPrefs(null));
      await repo2.load();
      await repo2.restoreFromBackup(raw);
      final h2 = repo2.activeHabits.first;
      final list = repo2.checkInsForDay(h2, day);
      expect(list.length, 2);
      expect(repo2.checkInCount(h2, day), 2);
      expect(repo2.isChecked(h2, day), true);
      await repo.flush();
      await repo2.flush();
    });

    test('v4 round-trip preserves active and tombstone records', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final day = DateTime(2026, 12, 21);
      final h = repo.activeHabits.first;
      await repo.checkIn(h, day);
      await repo.updateCheckInNote(h, day, '活跃日志');
      final day2 = DateTime(2026, 12, 22);
      await repo.checkIn(h, day2);
      await repo.updateCheckInNote(h, day2, '撤销日志');
      await repo.undoCheckIn(h, day2);
      await repo.flush();

      final raw = await repo.exportBackup();

      final db2 = await openTestDatabase();
      final repo2 = HabitRepository(db2, legacy: FakeLegacyPrefs(null));
      await repo2.load();
      await repo2.restoreFromBackup(raw);

      final h2 = repo2.activeHabits.first;
      final activeRecs = repo2.checkInsForDay(h2, day);
      expect(activeRecs.length, 1);
      expect(activeRecs.single.note, '活跃日志');

      final all = (await HabitDao(db2.db).loadCheckIns());
      final tombstone = all.firstWhere((c) => c.dateKey == '2026-12-22');
      expect(tombstone.deleted, true);
      expect(tombstone.note, '撤销日志');
      await repo.flush();
      await repo2.flush();
    });

    test('v4 round-trip preserves multiple target histories', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      final habit = await repo.addHabit(
        name: '习惯',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
      );
      final now = DateTime.now();
      final d1 = DateTime(now.year, now.month, now.day);
      final d2 = d1.add(const Duration(days: 7));
      await repo.setDailyTarget(habit, 3, effectiveDate: d1);
      await repo.setDailyTarget(habit, 7, effectiveDate: d2);
      await repo.flush();

      final raw = await repo.exportBackup();

      final parsed = BackupCodec.parse(raw, nowMs: DateTime.now().millisecondsSinceEpoch);
      expect(parsed.targetHistories.length, greaterThanOrEqualTo(2));

      final db2 = await openTestDatabase();
      final repo2 = HabitRepository(db2, legacy: FakeLegacyPrefs(null));
      await repo2.load();
      await repo2.restoreFromBackup(raw);

      // verify via targetFor behavior
      final h2 = repo2.activeHabits.first;
      expect(repo2.targetFor(h2, d1), 3);
      expect(repo2.targetFor(h2, d2), 7);
      await repo.flush();
      await repo2.flush();
    });

    test('inconsistent cache value still restores (cache recomputed)', () async {
      // Build a v4 backup where cached dailyTargetCount=99 but targetHistory says 1.
      final raw = jsonEncode({
        'version': 4,
        'data': {
          'habits': [
            {
              ..._v3Habit(),
              'dailyTargetCount': 99,
              'reminderTimes': [],
              'reminderSoundUri': null,
              'reminderSoundName': null,
              'targetHistory': [
                {
                  'id': 0,
                  'habitId': 'h1',
                  'dailyTargetCount': 1,
                  'effectiveDate': '1970-01-01',
                  'createdAtMs': 1000,
                },
              ],
            },
          ],
          'checkIns': [_v3CheckIn()],
          'categories': [_v3Category()],
          'meta': {'deviceId': 'dev'},
        },
      });

      final repo = await openTestRepository();
      await repo.restoreFromBackup(raw);
      final h = repo.activeHabits.first;
      // today's effective target = 1, so cache recomputed to 1 (not 99)
      expect(h.dailyTargetCount, 1);
      await repo.flush();
    });

    test('invalid target history is rejected', () async {
      // dailyTargetCount out of range
      final raw1 = jsonEncode({
        'version': 4,
        'data': {
          'habits': [
            {
              ..._v3Habit(),
              'dailyTargetCount': 1,
              'reminderTimes': [],
              'targetHistory': [
                {
                  'id': 0,
                  'habitId': 'h1',
                  'dailyTargetCount': 0,
                  'effectiveDate': '2026-12-21',
                  'createdAtMs': 1000,
                },
              ],
            },
          ],
          'checkIns': [],
          'categories': [_v3Category()],
          'meta': {'deviceId': 'dev'},
        },
      });
      expect(() => BackupCodec.parse(raw1, nowMs: 9999), throwsA(isA<FormatException>()));

      // duplicate effective date
      final raw2 = jsonEncode({
        'version': 4,
        'data': {
          'habits': [
            {
              ..._v3Habit(),
              'dailyTargetCount': 1,
              'reminderTimes': [],
              'targetHistory': [
                {'id': 0, 'habitId': 'h1', 'dailyTargetCount': 2, 'effectiveDate': '2026-12-21', 'createdAtMs': 1000},
                {'id': 0, 'habitId': 'h1', 'dailyTargetCount': 3, 'effectiveDate': '2026-12-21', 'createdAtMs': 1000},
              ],
            },
          ],
          'checkIns': [],
          'categories': [_v3Category()],
          'meta': {'deviceId': 'dev'},
        },
      });
      expect(() => BackupCodec.parse(raw2, nowMs: 9999), throwsA(isA<FormatException>()));
    });

    test('v4 sound uri and name save and restore', () async {
      final raw = jsonEncode({
        'version': 4,
        'data': {
          'habits': [
            {
              ..._v3Habit(),
              'dailyTargetCount': 1,
              'reminderTimes': [],
              'reminderSoundUri': 'content://media/sound/1',
              'reminderSoundName': '自定义铃声',
              'targetHistory': [
                {'id': 0, 'habitId': 'h1', 'dailyTargetCount': 1, 'effectiveDate': '1970-01-01', 'createdAtMs': 1000},
              ],
            },
          ],
          'checkIns': [_v3CheckIn()],
          'categories': [_v3Category()],
          'meta': {'deviceId': 'dev'},
        },
      });

      final repo = await openTestRepository();
      await repo.restoreFromBackup(raw);
      final h = repo.activeHabits.first;
      expect(h.reminderSoundUri, 'content://media/sound/1');
      expect(h.reminderSoundName, '自定义铃声');

      // round-trip export preserves
      final exported = await repo.exportBackup();
      final parsed = BackupCodec.parse(exported, nowMs: DateTime.now().millisecondsSinceEpoch);
      final eh = parsed.habits.first;
      expect(eh.reminderSoundUri, 'content://media/sound/1');
      expect(eh.reminderSoundName, '自定义铃声');
      await repo.flush();
    });

    test('targetFor by date after restore reflects history', () async {
      final raw = jsonEncode({
        'version': 4,
        'data': {
          'habits': [
            {
              ..._v3Habit(),
              'dailyTargetCount': 1,
              'reminderTimes': [],
              'targetHistory': [
                {'id': 0, 'habitId': 'h1', 'dailyTargetCount': 1, 'effectiveDate': '1970-01-01', 'createdAtMs': 1000},
                {'id': 0, 'habitId': 'h1', 'dailyTargetCount': 6, 'effectiveDate': '2026-12-25', 'createdAtMs': 1000},
              ],
            },
          ],
          'checkIns': [_v3CheckIn()],
          'categories': [_v3Category()],
          'meta': {'deviceId': 'dev'},
        },
      });

      final repo = await openTestRepository();
      await repo.restoreFromBackup(raw);
      final h = repo.activeHabits.first;
      final early = DateTime(2026, 12, 20);
      final late = DateTime(2026, 12, 26);
      expect(repo.targetFor(h, early), 1);
      expect(repo.targetFor(h, late), 6);
      await repo.flush();
    });
  });
}


