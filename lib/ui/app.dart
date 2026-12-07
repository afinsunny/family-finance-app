import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import 'home_shell.dart';
import 'scope.dart';
import 'screens/lock.dart';
import 'screens/person_setup.dart';

class FamilyFinanceApp extends StatefulWidget {
  final Store store;
  const FamilyFinanceApp({super.key, required this.store});
  @override
  State<FamilyFinanceApp> createState() => _FamilyFinanceAppState();
}

class _FamilyFinanceAppState extends State<FamilyFinanceApp> with WidgetsBindingObserver {
  bool unlocked = false;
  DateTime? pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) pausedAt = DateTime.now();
    if (state == AppLifecycleState.resumed) {
      final p = pausedAt;
      if (p != null && DateTime.now().difference(p) > const Duration(minutes: 1) && widget.store.device.lockEnabled) {
        setState(() => unlocked = false);
      }
    }
  }

  ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4F46E5), brightness: b),
        cardTheme: const CardThemeData(elevation: 0.5),
        inputDecorationTheme: const InputDecorationTheme(isDense: true),
      );

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: widget.store,
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final d = widget.store.device;
          Widget home;
          if (d.personId == null) {
            home = const PersonSetupScreen();
          } else if (d.lockEnabled && !unlocked) {
            home = LockScreen(onUnlocked: () => setState(() => unlocked = true));
          } else {
            home = const HomeShell();
          }
          return MaterialApp(
            title: 'Family Finance',
            debugShowCheckedModeBanner: false,
            theme: _theme(Brightness.light),
            darkTheme: _theme(Brightness.dark),
            themeMode: switch (d.themeMode) {
              'light' => ThemeMode.light,
              'dark' => ThemeMode.dark,
              _ => ThemeMode.system,
            },
            locale: const Locale('en', 'IN'),
            supportedLocales: const [Locale('en', 'IN'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            home: home,
          );
        },
      ),
    );
  }
}
