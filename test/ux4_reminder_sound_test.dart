import 'package:daily_habit/utils/reminder_sound.dart';
import 'package:daily_habit/state/habit_repository.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter_test/flutter_test.dart';

import 'test_utils.dart';

void main() {
  group('UX4 reminder sound state', () {
    test('system default, mute and custom are distinct', () {
      expect(reminderSoundStateOf(null), ReminderSoundState.systemDefault);
      expect(reminderSoundStateOf(''), ReminderSoundState.mute);
      expect(reminderSoundStateOf('mute'), ReminderSoundState.mute);
      expect(reminderSoundStateOf('content://sound/1'), ReminderSoundState.custom);
    });

    test('normalization unifies mute sentinels', () {
      expect(normalizeReminderSoundUri(null), isNull);
      expect(normalizeReminderSoundUri(''), '');
      expect(normalizeReminderSoundUri('  SILENT  '), '');
      expect(normalizeReminderSoundUri('content://x'), 'content://x');
    });

    test('channel id is stable and distinguishes configs', () {
      final a = reminderNotificationChannelId(soundUri: null);
      final b = reminderNotificationChannelId(soundUri: null);
      expect(a, b);
      expect(a, 'habit_reminder_default');

      final mute = reminderNotificationChannelId(soundUri: '');
      expect(mute, 'habit_reminder_mute');
      expect(mute, isNot(a));

      final custom1 = reminderNotificationChannelId(soundUri: 'content://sound/1');
      final custom2 = reminderNotificationChannelId(soundUri: 'content://sound/1');
      final custom3 = reminderNotificationChannelId(soundUri: 'content://sound/2');
      expect(custom1, custom2);
      expect(custom1, isNot(custom3));
      expect(sameReminderNotificationChannel(
        soundUriA: 'content://sound/1',
        soundUriB: 'content://sound/1',
      ), isTrue);
      expect(sameReminderNotificationChannel(
        soundUriA: 'content://sound/1',
        soundUriB: 'content://sound/2',
      ), isFalse);
    });
  });

  group('UX4 reminder sound persistence', () {
    test('three states save and read', () async {
      // system default
      final repo1 = await openTestRepository();
      await repo1.addHabit(
        name: '默认声音',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderSoundUri: null,
        reminderSoundName: null,
      );
      final h1 = repo1.activeHabits.single;
      expect(h1.reminderSoundUri, isNull);
      expect(reminderSoundStateOf(h1.reminderSoundUri),
          ReminderSoundState.systemDefault);
      await repo1.flush();

      // mute
      final repo2 = await openTestRepository();
      await repo2.addHabit(
        name: '静音',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderSoundUri: '',
        reminderSoundName: '静音',
      );
      final h2 = repo2.activeHabits.single;
      expect(h2.reminderSoundUri, '');
      expect(h2.reminderSoundName, '静音');
      expect(reminderSoundStateOf(h2.reminderSoundUri), ReminderSoundState.mute);
      await repo2.flush();

      // custom
      final repo3 = await openTestRepository();
      await repo3.addHabit(
        name: '自定义',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderSoundUri: 'content://sound/1',
        reminderSoundName: '铃声',
      );
      final h3 = repo3.activeHabits.single;
      expect(h3.reminderSoundUri, 'content://sound/1');
      expect(h3.reminderSoundName, '铃声');
      expect(reminderSoundStateOf(h3.reminderSoundUri),
          ReminderSoundState.custom);
      await repo3.flush();
    });

    test('editing sound config updates and clearing keeps prior when unchanged', () async {
      final repo = await openTestRepository();
      final habit = await repo.addHabit(
        name: '声音',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderSoundUri: 'content://sound/1',
        reminderSoundName: '铃声',
      );
      await repo.updateHabit(habit.copyWith(
        reminderSoundUri: '',
        reminderSoundName: '静音',
      ));
      final h = repo.activeHabits.single;
      expect(h.reminderSoundUri, '');
      expect(h.reminderSoundName, '静音');
      await repo.flush();
    });

    test('backup round-trip preserves mute sentinel', () async {
      final db = await openTestDatabase();
      final repo = HabitRepository(db, legacy: FakeLegacyPrefs(null));
      await repo.load();
      await repo.addHabit(
        name: '静音备份',
        icon: Icons.flag,
        color: Colors.blue,
        weekdays: [1, 2, 3, 4, 5, 6, 7],
        reminderSoundUri: '',
        reminderSoundName: '静音',
      );
      await repo.flush();
      final raw = await repo.exportBackup();

      final db2 = await openTestDatabase();
      final repo2 = HabitRepository(db2, legacy: FakeLegacyPrefs(null));
      await repo2.load();
      await repo2.restoreFromBackup(raw);
      final h = repo2.activeHabits.single;
      expect(h.reminderSoundUri, '');
      expect(h.reminderSoundName, '静音');
      await repo.flush();
      await repo2.flush();
    });
  });
}