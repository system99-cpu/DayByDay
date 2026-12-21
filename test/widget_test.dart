
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_utils.dart';

void main() {
  test('打卡、连续天数与备份往返', () async {
    final repo = await openTestRepository();

    final habit = await repo.addHabit(
      name: '喝水',
      icon: Icons.water_drop,
      color: Colors.blue,
      weekdays: [1, 2, 3, 4, 5, 6, 7],
    );

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    await repo.toggleCheckIn(habit, today);
    await repo.toggleCheckIn(
        habit, DateTime(today.year, today.month, today.day - 1));
    expect(repo.currentStreak(habit, today), 2);
    // 习惯今天刚创建，最长连续只从创建日起算，因此当前为 1。
    expect(repo.longestStreak(habit, today), 1);
    expect(repo.doneCountOn(today), 1);
    expect(repo.scheduledCountOn(today), 1);

    // 把创建时间改到 5 天前后恢复，验证最长连续统计覆盖历史打卡。
    final rawBackup = await repo.exportBackup();
    final map = jsonDecode(rawBackup) as Map<String, dynamic>;
    final habits = (map['data'] as Map<String, dynamic>)['habits'] as List;
    final created = DateTime(today.year, today.month, today.day - 5)
        .millisecondsSinceEpoch;
    (habits.first as Map<String, dynamic>)['createdAtMs'] = created;
    await repo.restoreFromBackup(jsonEncode(map));
    final restoredHabit = repo.activeHabits.first;
    expect(repo.currentStreak(restoredHabit, today), 2);
    expect(repo.longestStreak(restoredHabit, today), 2);

    await repo.toggleCheckIn(habit, today);
    expect(repo.isChecked(habit, today), false);
    expect(repo.currentStreak(habit, today), 1);

    // 导出 v2 备份并恢复到全新仓库（内存库）。
    await repo.flush();
    final backup = await repo.exportBackup();
    final restored = await openTestRepository();
    await restored.restoreFromBackup(backup);
    expect(restored.activeHabits.length, 1);
    expect(restored.isChecked(restored.activeHabits.first, today), false);
    expect(restored.isChecked(restored.activeHabits.first,
        DateTime(today.year, today.month, today.day - 1)), true);

    await repo.deleteHabit(habit.id);
    expect(repo.activeHabits, isEmpty);
    await repo.flush();
  });
}
