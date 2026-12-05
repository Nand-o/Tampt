import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_services.dart';
import 'core/theme/tampt_theme.dart';
import 'data/settings_store.dart';
import 'features/history/history_screen.dart';
import 'features/home/home_screen.dart';
import 'features/session/session_screen.dart';
import 'features/settings/privacy_help_screen.dart';
import 'features/settings/settings_screen.dart';

/// R2-NAV: Mulai sebagai rumah tanpa bottom navigation; Riwayat & Pengaturan di header stage.
GoRouter buildRouter() => GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(
          path: '/session/:id',
          builder: (_, state) => SessionScreen(
            sessionId: state.pathParameters['id']!,
            autoStart: state.extra == true,
          ),
        ),
        GoRoute(path: '/history', builder: (_, _) => const HistoryScreen()),
        GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        GoRoute(path: '/settings/privacy', builder: (_, _) => const PrivacyHelpScreen()),
      ],
    );

class TamptApp extends StatefulWidget {
  const TamptApp({super.key, required this.services});
  final AppServices services;

  @override
  State<TamptApp> createState() => _TamptAppState();
}

class _TamptAppState extends State<TamptApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider.value(value: widget.services),
        ChangeNotifierProvider<SettingsStore>.value(value: widget.services.settings),
      ],
      child: Consumer<SettingsStore>(
        builder: (context, settings, _) => MaterialApp.router(
          title: 'Tampt',
          debugShowCheckedModeBanner: false,
          theme: buildTamptTheme(Brightness.light),
          darkTheme: buildTamptTheme(Brightness.dark),
          themeMode: settings.themeMode,
          routerConfig: _router,
        ),
      ),
    );
  }
}
