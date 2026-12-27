import 'package:fintrack_data/fintrack_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'format.dart';
import 'l10n/gen/app_localizations.dart';
import 'providers.dart';
import 'screens/accounts.dart';
import 'screens/activity.dart';
import 'screens/add.dart';
import 'screens/backup.dart';
import 'screens/budget.dart';
import 'screens/debt.dart';
import 'screens/home.dart';
import 'screens/import.dart';
import 'screens/insights.dart';
import 'screens/categories.dart';
import 'screens/dashboard_settings.dart';
import 'screens/more.dart';
import 'screens/notifications.dart';
import 'screens/recurring.dart';
import 'screens/reports.dart';
import 'screens/security.dart';
import 'screens/shell.dart';
import 'theme.dart';

class FinTrackApp extends StatefulWidget {
  const FinTrackApp({super.key, this.locale, this.themeMode, this.gate});
  final Locale? locale;
  final ThemeMode? themeMode;

  /// Pembungkus seluruh tampilan, misalnya layar kunci.
  final Widget Function(Widget child)? gate;

  @override
  State<FinTrackApp> createState() => _FinTrackAppState();
}

class _FinTrackAppState extends State<FinTrackApp> {
  final _router = GoRouter(
    routes: [
      ShellRoute(
        builder: (_, state, child) =>
            Shell(location: state.uri.path, child: child),
        routes: [
          for (final (path, screen) in const [
            ('/', HomeScreen()),
            ('/activity', ActivityScreen()),
            ('/add', AddScreen()),
            ('/accounts', AccountsScreen()),
            ('/more', MoreScreen()),
            ('/security', SecurityScreen()),
            ('/backup', BackupScreen()),
            ('/import', ImportScreen()),
            ('/budget', BudgetScreen()),
            ('/debt', DebtScreen()),
            ('/bills', RecurringScreen()),
            ('/reports', ReportScreen()),
            ('/insights', InsightScreen()),
            ('/categories', CategoryScreen()),
            ('/dashboard', DashboardSettingsScreen()),
            ('/notifications', NotificationScreen()),
          ])
            GoRoute(
              path: path,
              pageBuilder: (_, __) => NoTransitionPage(child: screen),
            ),
        ],
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'FinTrack',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    themeMode: widget.themeMode ?? ThemeMode.system,
    locale: widget.locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: _router,
    builder: (_, child) => _Seed(child: widget.gate?.call(child!) ?? child!),
  );
}

/// Mengisi kategori bawaan saat pertama kali dibuka.
class _Seed extends ConsumerStatefulWidget {
  const _Seed({required this.child});
  final Widget child;

  @override
  ConsumerState<_Seed> createState() => _SeedState();
}

class _SeedState extends ConsumerState<_Seed> {
  var _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done) return;
    _done = true;
    final t = context.t;
    ref
        .read(repositoryProvider)
        .seedCategories(
          income: [t.catSalary, t.catOtherIncome],
          expense: [
            t.catFood,
            t.catTransport,
            t.catShopping,
            t.catBills,
            t.catOtherExpense,
          ],
        );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
