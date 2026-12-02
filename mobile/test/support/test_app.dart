import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tampt/app.dart';
import 'package:tampt/app_services.dart';
import 'package:tampt/data/settings_store.dart';

import 'fakes.dart';

Future<AppServices> testServices(ScriptedApi api, {Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final settings = await SettingsStore.load();
  return AppServices(settings: settings, sessions: MemorySessionStore(), api: api);
}

TamptApp testApp(AppServices services) => TamptApp(services: services);

bool _fontsLoaded = false;

/// Muat font yang dibundel agar render tes (dan PNG pratinjau) memakai tipografi asli.
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  await load('PlusJakartaSans', [for (final w in [400, 500, 600, 700]) 'assets/fonts/PlusJakartaSans-$w.ttf']);
  await load('IBMPlexMono', [for (final w in [400, 500, 600, 700]) 'assets/fonts/IBMPlexMono-$w.ttf']);
  final symbols = Directory('${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev')
      .listSync()
      .whereType<Directory>()
      .firstWhere((d) => d.path.contains('material_symbols_icons-'));
  await load('packages/material_symbols_icons/MaterialSymbolsRounded',
      ['${symbols.path}/lib/fonts/MaterialSymbolsRounded.ttf']);
  await load('packages/material_symbols_icons/MaterialSymbolsOutlined',
      ['${symbols.path}/lib/fonts/MaterialSymbolsOutlined.ttf']);
}

/// Ukuran layar acuan desain (390×844 dp).
void setPhoneSize(WidgetTester tester, {double width = 390, double height = 844}) {
  tester.view.physicalSize = Size(width * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}
