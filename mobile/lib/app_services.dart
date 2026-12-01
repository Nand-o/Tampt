import 'core/config.dart';
import 'data/api/compose_api.dart';
import 'data/db/tampt_database.dart';
import 'data/session_repository.dart';
import 'data/settings_store.dart';

/// Dependensi aplikasi, dirangkai lewat konstruktor (tanpa service locator).
class AppServices {
  AppServices({required this.settings, required this.sessions, required this.api});

  final SettingsStore settings;
  final SessionRepository sessions;
  final ComposeApi api;

  static Future<AppServices> create() async {
    final settings = await SettingsStore.load();
    final db = await TamptDatabase.open();
    return AppServices(
      settings: settings,
      sessions: SessionRepository(db),
      api: HttpComposeApi(baseUrl: AppConfig.apiBaseUrl, installId: settings.installId, appKey: AppConfig.appKey),
    );
  }
}
