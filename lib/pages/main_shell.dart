import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/reminder_scheduler_service.dart';
import 'calendar_page.dart';
import 'home_page.dart';
import 'settings_page.dart';
import 'stats_page.dart';
/// 底部导航壳：今日 / 日历 / 统计 / 设置。
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    ReminderSchedulerService.pendingHabitId.addListener(_onReminderTap);
  }

  @override
  void dispose() {
    ReminderSchedulerService.pendingHabitId.removeListener(_onReminderTap);
    super.dispose();
  }

  void _onReminderTap() {
    // 通知点击后切到“今日”页，由 HomePage 定位到对应习惯。
    if (ReminderSchedulerService.pendingHabitId.value != null && _index != 0) {
      setState(() => _index = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const HomePage(),
      const CalendarPage(),
      const StatsPage(),
      const SettingsPage(),
    ];
    final controller = LocaleController.instance;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Scaffold(
        body: IndexedStack(index: _index, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.today_outlined),
              selectedIcon: const Icon(Icons.today),
              label: tr('今日'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month),
              label: tr('日历'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights),
              label: tr('统计'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: tr('设置'),
            ),
          ],
        ),
      ),
    );
  }
}
