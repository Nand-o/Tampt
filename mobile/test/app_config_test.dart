import 'package:flutter_test/flutter_test.dart';
import 'package:tampt/core/config.dart';

void main() {
  test('debug memakai backend emulator saat URL belum diatur', () {
    expect(
      AppConfig.resolveApiBaseUrl('', release: false),
      'http://10.0.2.2:8000',
    );
    expect(
      AppConfig.resolveApiBaseUrl('http://192.168.1.10:8000/', release: false),
      'http://192.168.1.10:8000',
    );
  });

  test('release menerima HTTPS dan mempertahankan awalan path backend', () {
    expect(
      AppConfig.resolveApiBaseUrl(
        'https://tampt.example.com:8443/api/',
        release: true,
      ),
      'https://tampt.example.com:8443/api',
    );
  });

  for (final url in [
    '',
    'http://tampt.example.com',
    'https:tanpa-host',
    'https://',
    'https://pengguna@tampt.example.com',
    'https://tampt.example.com?uji=1',
    'https://tampt.example.com#uji',
    'https://tampt.example.com:65536',
    ' https://tampt.example.com',
  ]) {
    test('release menolak URL ${url.isEmpty ? '(kosong)' : url}', () {
      expect(
        () => AppConfig.resolveApiBaseUrl(url, release: true),
        throwsStateError,
      );
    });
  }
}
