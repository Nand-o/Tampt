/// Konfigurasi build. Atur dengan `--dart-define`, contoh:
///   flutter run --dart-define=TAMPT_API_URL=http://192.168.1.10:8000
abstract final class AppConfig {
  /// Bawaan `10.0.2.2` = alamat laptop dari emulator Android.
  static const apiBaseUrl = String.fromEnvironment('TAMPT_API_URL', defaultValue: 'http://10.0.2.2:8000');

  /// Kunci bersama opsional, harus sama dengan `TAMPT_APP_KEY` di backend.
  static const appKey = String.fromEnvironment('TAMPT_APP_KEY');

  static const privacyPolicyUrl = String.fromEnvironment('TAMPT_PRIVACY_URL');
  static const supportEmail = String.fromEnvironment('TAMPT_SUPPORT_EMAIL');

  static const maxInputChars = 3000;
  static const maxAnswerChars = 600;
}
