import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/app_localizations.dart';
import 'pages/library_page.dart';
import 'pages/onboarding_page.dart';
import 'pages/settings_page.dart';
import 'pages/sync_page.dart';
import 'services/music_service.dart';
import 'services/quality_service.dart';
import 'services/shell_controller.dart';
import 'theme/app_theme.dart';
import 'theme/theme_provider.dart';
import 'widgets/mini_player.dart';

void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => AppLocalizations()),
        ChangeNotifierProvider(create: (_) => MusicService()),
        ChangeNotifierProvider(create: (_) => ShellController()),
        ChangeNotifierProvider(create: (_) => QualityService()),
      ],
      child: const RosewaxApp(),
    ),
  );
}

class RosewaxApp extends StatelessWidget {
  const RosewaxApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: theme.isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: theme.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: theme.isDark ? kBg2 : Colors.white,
        systemNavigationBarIconBrightness: theme.isDark ? Brightness.light : Brightness.dark,
      ),
      child: MaterialApp(
        title: 'Rosewax',
        debugShowCheckedModeBanner: false,
        theme: lightTheme(),
        darkTheme: darkTheme(),
        themeMode: theme.themeMode,
        home: const _Startup(),
      ),
    );
  }
}

class _Startup extends StatefulWidget {
  const _Startup();
  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  bool? _onboardingDone;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _onboardingDone = p.getBool('onboarding_done') ?? false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_onboardingDone == null) return const Scaffold();
    if (!_onboardingDone!) {
      return OnboardingPage(onDone: () => setState(() => _onboardingDone = true));
    }
    return const AppShell();
  }
}

class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    final loc = context.watch<AppLocalizations>();
    final shell = context.watch<ShellController>();

    return PopScope(
      // Retour depuis Synchro ou Réglages : revient à la bibliothèque.
      canPop: shell.tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.go(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: shell.tab,
          children: const [LibraryPage(), SyncPage(), SettingsPage()],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            NavigationBar(
              selectedIndex: shell.tab,
              onDestinationSelected: shell.go,
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.library_music_outlined),
                  selectedIcon: const Icon(Icons.library_music_rounded),
                  label: loc.t('nav_library'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.wifi_rounded),
                  selectedIcon: const Icon(Icons.wifi_rounded),
                  label: loc.t('nav_sync'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.tune_rounded),
                  selectedIcon: const Icon(Icons.tune_rounded),
                  label: loc.t('nav_settings'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
