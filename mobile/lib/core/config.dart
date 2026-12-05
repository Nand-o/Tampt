import 'package:flutter/foundation.dart';

/// Konfigurasi build. Atur dengan `--dart-define`, contoh:
///   flutter run --dart-define=TAMPT_API_URL=http://192.168.1.10:8000
abstract final class AppConfig {
  static const _configuredApiUrl = String.fromEnvironment('TAMPT_API_URL');

  static String get apiBaseUrl => resolveApiBaseUrl(_configuredApiUrl, release: kReleaseMode);

  static String resolveApiBaseUrl(String configured, {required bool release}) {
    if (release) {
      final uri = Uri.tryParse(configured);
      if (uri == null ||
          configured.trim() != configured ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.authority.contains('@') ||
          uri.hasQuery ||
          uri.hasFragment ||
          uri.port < 1 ||
          uri.port > 65535) {
        throw StateError('Build release membutuhkan URL backend HTTPS yang valid di TAMPT_API_URL.');
      }
    } else if (configured.isEmpty) {
      return 'http://10.0.2.2:8000';
    }
    return configured.replaceFirst(RegExp(r'/+$'), '');
  }

  /// Kunci bersama opsional, harus sama dengan `TAMPT_APP_KEY` di backend.
  static const appKey = String.fromEnvironment('TAMPT_APP_KEY');

  static const privacyPolicyUrl = String.fromEnvironment('TAMPT_PRIVACY_URL');
  static const supportEmail = String.fromEnvironment('TAMPT_SUPPORT_EMAIL');

  static const maxInputChars = 3000;
  static const maxAnswerChars = 600;
}
