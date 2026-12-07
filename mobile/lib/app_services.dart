import 'core/config.dart';
import 'core/external_links.dart';
import 'data/api/compose_api.dart';
import 'data/db/tampt_database.dart';
import 'data/session_repository.dart';
import 'data/settings_store.dart';

/// Dependensi aplikasi, dirangkai lewat konstruktor (tanpa service locator).
class AppServices {
  AppServices({
    required this.settings,
    required this.sessions,
    required this.api,
    TamptLinks? links,
    ExternalLinkLauncher? linkLauncher,
    DateTime Function()? clock,
  })  : links = links ?? AppConfig.links,
        linkLauncher = linkLauncher ?? const UrlLauncherService(),
        clock = clock ?? DateTime.now;

  final SettingsStore settings;
  final SessionStore sessions;
  final ComposeApi api;
  final TamptLinks links;
  final ExternalLinkLauncher linkLauncher;
  final DateTime Function() clock;

  Future<void> deleteLocalData() async {
    await sessions.deleteAll();
    // Pilihan Beranda, tema, dan persetujuan adalah preferensi. ID instalasi dipakai untuk kuota.
    await settings.clearHomeDraft();
  }

  static Future<AppServices> create() async {
    final apiBaseUrl = AppConfig.apiBaseUrl;
    final settings = await SettingsStore.load();
    final db = await TamptDatabase.open();
    return AppServices(
      settings: settings,
      sessions: SessionRepository(db),
      api: HttpComposeApi(baseUrl: apiBaseUrl, installId: settings.installId, appKey: AppConfig.appKey),
    );
  }
}
