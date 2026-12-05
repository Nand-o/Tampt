import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tampt/app.dart';
import 'package:tampt/app_services.dart';
import 'package:tampt/core/config.dart';
import 'package:tampt/core/external_links.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/settings_store.dart';

import 'fakes.dart';

Future<AppServices> testServices(
  ComposeApi api, {
  Map<String, Object> prefs = const {},
  int requiredNoticeVersion = SettingsStore.currentNoticeVersion,
  TamptLinks? links,
  ExternalLinkLauncher? linkLauncher,
  DateTime Function()? clock,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final settings = await SettingsStore.load(requiredNoticeVersion: requiredNoticeVersion);
  return AppServices(
    settings: settings,
    sessions: MemorySessionStore(),
    api: api,
    links: links,
    linkLauncher: linkLauncher,
    clock: clock,
  );
}

TamptApp testApp(AppServices services) => TamptApp(services: services);

bool _fontsLoaded = false;

/// Muat font yang dibundel agar render tes (dan PNG pratinjau) memakai tipografi asli.
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(
        Future.value(ByteData.sublistView(File(f).readAsBytesSync())),
      );
    }
    await loader.load();
  }

  await load('PlusJakartaSans', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/PlusJakartaSans-$w.ttf',
  ]);
  await load('IBMPlexMono', [
    for (final w in [400, 500, 600, 700]) 'assets/fonts/IBMPlexMono-$w.ttf',
  ]);
  final configFile = File('.dart_tool/package_config.json').absolute;
  final config =
      jsonDecode(configFile.readAsStringSync()) as Map<String, dynamic>;
  final packages = (config['packages'] as List).cast<Map<String, dynamic>>();
  final symbols = packages.firstWhere(
    (package) => package['name'] == 'material_symbols_icons',
  );
  final rootUri = symbols['rootUri'] as String;
  final fontDirectory = configFile.uri
      .resolve(rootUri.endsWith('/') ? rootUri : '$rootUri/')
      .resolve('lib/fonts/');
  await load('packages/material_symbols_icons/MaterialSymbolsRounded', [
    File.fromUri(fontDirectory.resolve('MaterialSymbolsRounded.ttf')).path,
  ]);
  await load('packages/material_symbols_icons/MaterialSymbolsOutlined', [
    File.fromUri(fontDirectory.resolve('MaterialSymbolsOutlined.ttf')).path,
  ]);
  _fontsLoaded = true;
}

/// Ukuran layar acuan desain (390×844 dp).
void setPhoneSize(WidgetTester tester, {double width = 390, double height = 844}) {
  tester.view.physicalSize = Size(width * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}
