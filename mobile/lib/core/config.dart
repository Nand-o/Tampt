import 'package:flutter/foundation.dart';

/// Status ketersediaan alamat kebijakan privasi atau kontak bantuan (DEC-07).
enum LinkStatus { configured, debugPlaceholder, unavailable }

@immutable
class ExternalEndpoint {
  const ExternalEndpoint({required this.status, this.uri, this.address});

  final LinkStatus status;
  final Uri? uri;

  /// Alamat URL atau email yang ditampilkan dan dapat disalin pengguna.
  final String? address;

  bool get isConfigured => status == LinkStatus.configured;
  bool get isPlaceholder => status == LinkStatus.debugPlaceholder;
  bool get isAvailable => uri != null && address != null;
}

@immutable
class TamptLinks {
  const TamptLinks({required this.privacyPolicy, required this.supportEmail});

  factory TamptLinks.fromConfig({
    String privacyPolicyUrl = AppConfig.privacyPolicyUrl,
    String supportEmail = AppConfig.supportEmail,
    bool release = kReleaseMode,
  }) =>
      TamptLinks(
        privacyPolicy: AppConfig.resolvePrivacyPolicy(privacyPolicyUrl, release: release),
        supportEmail: AppConfig.resolveSupportEmail(supportEmail, release: release),
      );

  final ExternalEndpoint privacyPolicy;
  final ExternalEndpoint supportEmail;
}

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

  /// Placeholder sintetis khusus pengujian debug saat konfigurasi tim belum diisi (DEC-07).
  static const debugPrivacyPolicyPlaceholder = 'https://tampt.example.com/privasi';
  static const debugSupportEmailPlaceholder = 'dukungan-uji@tampt.example.com';

  static final _whitespace = RegExp(r'\s');
  static final _emailPattern = RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$');

  static TamptLinks get links => TamptLinks.fromConfig();

  static ExternalEndpoint resolvePrivacyPolicy(String configured, {required bool release}) {
    final raw = configured.trim();
    if (raw.isEmpty) {
      if (release) return const ExternalEndpoint(status: LinkStatus.unavailable);
      return ExternalEndpoint(
        status: LinkStatus.debugPlaceholder,
        uri: Uri.parse(debugPrivacyPolicyPlaceholder),
        address: debugPrivacyPolicyPlaceholder,
      );
    }
    final uri = _whitespace.hasMatch(raw) ? null : Uri.tryParse(raw);
    final schemeOk = uri != null && (uri.scheme == 'https' || (!release && uri.scheme == 'http'));
    final portOk = uri != null && (!uri.hasPort || (uri.port >= 1 && uri.port <= 65535));
    if (uri == null || !schemeOk || uri.host.isEmpty || uri.authority.contains('@') || !portOk) {
      return const ExternalEndpoint(status: LinkStatus.unavailable);
    }
    return ExternalEndpoint(status: LinkStatus.configured, uri: uri, address: raw);
  }

  static ExternalEndpoint resolveSupportEmail(String configured, {required bool release}) {
    var raw = configured.trim();
    if (raw.isEmpty) {
      if (release) return const ExternalEndpoint(status: LinkStatus.unavailable);
      return ExternalEndpoint(
        status: LinkStatus.debugPlaceholder,
        uri: _mailtoUri(debugSupportEmailPlaceholder, subject: 'Bantuan Tampt (Uji)'),
        address: debugSupportEmailPlaceholder,
      );
    }
    if (raw.toLowerCase().startsWith('mailto:')) {
      raw = raw.substring('mailto:'.length).trim();
    }
    if (!_emailPattern.hasMatch(raw) || raw.contains('..') || raw.startsWith('.') || raw.endsWith('.')) {
      return const ExternalEndpoint(status: LinkStatus.unavailable);
    }
    return ExternalEndpoint(
      status: LinkStatus.configured,
      uri: _mailtoUri(raw, subject: 'Bantuan Tampt'),
      address: raw,
    );
  }

  static Uri _mailtoUri(String email, {required String subject}) =>
      Uri(scheme: 'mailto', path: email, query: 'subject=${Uri.encodeComponent(subject)}');

  static const maxInputChars = 3000;
  static const maxAnswerChars = 600;
}
