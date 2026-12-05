import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:tampt/core/external_links.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeUrlLauncherPlatform extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  _FakeUrlLauncherPlatform({this.launchResult = true});

  bool launchResult;
  Object? error;
  String? lastUrl;
  LaunchOptions? lastOptions;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    lastUrl = url;
    lastOptions = options;
    if (error != null) throw error!;
    return launchResult;
  }
}

void main() {
  late UrlLauncherPlatform originalPlatform;

  setUp(() {
    originalPlatform = UrlLauncherPlatform.instance;
  });

  tearDown(() {
    UrlLauncherPlatform.instance = originalPlatform;
  });

  test('UrlLauncherService membuka tautan dalam mode aplikasi eksternal', () async {
    final platform = _FakeUrlLauncherPlatform(launchResult: true);
    UrlLauncherPlatform.instance = platform;
    const service = UrlLauncherService();
    final uri = Uri.parse('https://tampt.example.com/privasi');

    expect(await service.open(uri), isTrue);
    expect(platform.lastUrl, 'https://tampt.example.com/privasi');
    expect(platform.lastOptions?.mode, PreferredLaunchMode.externalApplication);
  });

  test('UrlLauncherService mengembalikan false saat platform gagal atau melempar pengecualian', () async {
    final failing = _FakeUrlLauncherPlatform(launchResult: false);
    UrlLauncherPlatform.instance = failing;
    const service = UrlLauncherService();
    final mail = Uri.parse('mailto:tim@tampt.example.com?subject=Bantuan%20Tampt');

    expect(await service.open(mail), isFalse);

    failing.error = PlatformException(code: 'ACTIVITY_NOT_FOUND');
    expect(await service.open(mail), isFalse);
  });
}
