import 'package:url_launcher/url_launcher.dart' as launcher;

/// Pembuka tautan eksternal (browser atau aplikasi email), dapat diganti tiruan pada tes.
abstract interface class ExternalLinkLauncher {
  Future<bool> open(Uri uri);
}

class UrlLauncherService implements ExternalLinkLauncher {
  const UrlLauncherService();

  @override
  Future<bool> open(Uri uri) async {
    try {
      return await launcher.launchUrl(uri, mode: launcher.LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
