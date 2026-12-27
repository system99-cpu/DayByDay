import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'db/app_database.dart';
import 'l10n/app_localizations.dart';
import 'l10n/l10n_text.dart';
import 'pages/main_shell.dart';
import 'services/reminder_scheduler_service.dart';
import 'services/reminder_sync_coordinator.dart';
import 'state/habit_repository.dart';
import 'storage/legacy_prefs.dart';
import 'widgets/notification_permission_prompt.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDatabase.openDefault();
  final repo = HabitRepository(db, legacy: LegacyPrefs());
  await repo.load();
  await LocaleController.instance.load();
  await ReminderSchedulerService.initializeTapHandling();
  final coordinator = ReminderSyncCoordinator(repo);
  runApp(DailyHabitApp(repository: repo, reminderCoordinator: coordinator));
}

class DailyHabitApp extends StatefulWidget {
  const DailyHabitApp({
    super.key,
    required this.repository,
    this.reminderCoordinator,
  });

  final HabitRepository repository;
  final ReminderSyncCoordinator? reminderCoordinator;

  @override
  State<DailyHabitApp> createState() => _DailyHabitAppState();
}

class _DailyHabitAppState extends State<DailyHabitApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LocaleController.instance.load();
    final coordinator = widget.reminderCoordinator;
    if (coordinator != null) {
      unawaited(coordinator.start());
    }
  }

  @override
  void dispose() {
    widget.reminderCoordinator?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    LocaleController.instance.refreshSystemLocale();
  }

  @override
  Widget build(BuildContext context) {
    final controller = LocaleController.instance;
    return ChangeNotifierProvider.value(
      value: widget.repository,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return MaterialApp(
            key: ValueKey('app-${controller.language.name}-${controller.languageCode}'),
            title: tr('至千里'),
            debugShowCheckedModeBanner: false,
            theme: _buildTheme(),
            locale: controller.materialLocale,
            supportedLocales: const [Locale('zh'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const _Root(),
          );
        },
      ),
    );
  }
}

ThemeData _buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF6C8CFF),
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFFF7F6FB),
    appBarTheme: const AppBarTheme(
      centerTitle: false,
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF1F0F7),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    if (!repo.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (repo.legacyMigrationError != null) {
      return const _MigrationErrorPage();
    }
    return const NotificationPermissionPrompt(child: MainShell());
  }
}

/// 启动迁移失败错误页：不进入主界面，旧数据保留。
class _MigrationErrorPage extends StatelessWidget {
  const _MigrationErrorPage();

  @override
  Widget build(BuildContext context) {
    final repo = context.watch<HabitRepository>();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 56, color: scheme.error),
                const SizedBox(height: 16),
                const Text(
                  '数据升级失败，原数据未改动。请重试或联系支持。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                Text(
                  repo.legacyMigrationError ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(120, 44)),
                  onPressed: () => repo.load(),
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
