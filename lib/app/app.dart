import 'dart:io';

import '../widgets/brand_logo.dart';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../core/constants/app_strings.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/phone_theme.dart';
import '../database/app_database.dart';
import '../features/security/presentation/auth_gate.dart';
import '../features/shell/presentation/app_shell.dart';
import '../services/auth_service.dart';
import '../repositories/category_repository.dart';
import '../services/settings_service.dart';
import '../services/store_photo_service.dart';
import '../widgets/app_state_view.dart';

class TindahanNiEmbiApp extends StatefulWidget {
  const TindahanNiEmbiApp({super.key, this.database});
  final AppDatabase? database;
  @override
  State<TindahanNiEmbiApp> createState() => _State();
}

class _State extends State<TindahanNiEmbiApp> {
  late final AppDatabase db;
  late Future<Database> startup;
  AppThemePreference themePreference = AppThemePreference.system;
  int _sessionVersion = 0;

  @override
  void initState() {
    super.initState();
    db = widget.database ?? AppDatabase();
    startup = _bootstrap();
  }

  Future<Database> _bootstrap() async {
    final database = await db.database;
    await SqliteCategoryRepository(database)
        .ensureDefaultCategories(onlyIfEmpty: true);
    final settings = SettingsService(database);
    if (Platform.isAndroid) {
      try {
        await StorePhotoRecoveryService().recoverPending(settings);
      } catch (error) {
        debugPrint('Could not recover a store photo: $error');
      }
    }
    final savedPreference = await settings.themePreference;
    // Rebuild MaterialApp itself; FutureBuilder only rebuilds its home subtree.
    if (mounted) setState(() => themePreference = savedPreference);
    return database;
  }

  Future<void> _setThemePreference(AppThemePreference preference) async {
    final database = await db.database;
    await SettingsService(database).setThemePreference(preference);
    if (mounted) setState(() => themePreference = preference);
  }

  void retryStartup() => setState(() => startup = _bootstrap());

  void _restartAfterRestore() => setState(() {
    _sessionVersion++;
    startup = _bootstrap();
  });
  @override
  void dispose() {
    db.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppStrings.appName,
    debugShowCheckedModeBanner: false,
    builder: PhoneTheme.wrap,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: switch (themePreference) {
      AppThemePreference.system => ThemeMode.system,
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
    },
    themeAnimationDuration: Duration.zero,
    home: FutureBuilder(
      future: startup,
      builder: (_, s) {
        if (s.hasError) {
          return Scaffold(
            body: AppStateView.error(
              title: 'Could not start TindaSari PH',
              message: 'Your store data is safe. Please try again. If this continues, contact support and mention “database startup”.',
              actionLabel: 'Try Again',
              onAction: retryStartup,
            ),
          );
        }
        if (!s.hasData) {
          return const Scaffold(body: _StartupView());
        }
        return AuthGate(
          key: ValueKey('auth-session-$_sessionVersion'),
          auth: AuthService(s.data!),
          builder: (role, lock) => AppShell(
            database: s.data!,
            appDatabase: db,
            role: role,
            lock: lock,
            onThemePreferenceChanged: _setThemePreference,
            onDatabaseRestored: _restartAfterRestore,
          ),
        );
      },
    ),
  );
}

class _StartupView extends StatelessWidget {
  const _StartupView();

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const BrandLogo(size: 72),
        ),
        const SizedBox(height: 20),
        Text(
          AppStrings.appName,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        Text(
          'Preparing your store…',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 24),
        const SizedBox(width: 160, child: LinearProgressIndicator()),
      ],
    ),
  );
}
