import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_services.dart';
import 'core/theme/tampt_colors.dart';
import 'core/theme/tampt_theme.dart';
import 'core/widgets/brand.dart';
import 'data/settings_store.dart';

class TamptApp extends StatelessWidget {
  const TamptApp({super.key, required this.services});
  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider.value(value: services),
        ChangeNotifierProvider<SettingsStore>.value(value: services.settings),
      ],
      child: Consumer<SettingsStore>(
        builder: (context, settings, _) => MaterialApp(
          title: 'Tampt',
          debugShowCheckedModeBanner: false,
          theme: buildTamptTheme(Brightness.light),
          darkTheme: buildTamptTheme(Brightness.dark),
          themeMode: settings.themeMode,
          home: const _FoundationPreview(),
        ),
      ),
    );
  }
}

/// Sementara: layar inti ditambahkan pada fitur berikutnya.
class _FoundationPreview extends StatelessWidget {
  const _FoundationPreview();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          color: context.tc.surfaceStage,
          alignment: Alignment.center,
          child: const LogoLockup(),
        ),
      );
}
