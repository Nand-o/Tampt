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

  test('debug memakai placeholder uji saat kebijakan privasi dan bantuan kosong', () {
    final policy = AppConfig.resolvePrivacyPolicy('', release: false);
    expect(policy.status, LinkStatus.debugPlaceholder);
    expect(policy.isPlaceholder, isTrue);
    expect(policy.isAvailable, isTrue);
    expect(policy.address, AppConfig.debugPrivacyPolicyPlaceholder);
    expect(policy.uri, Uri.parse(AppConfig.debugPrivacyPolicyPlaceholder));

    final support = AppConfig.resolveSupportEmail('', release: false);
    expect(support.status, LinkStatus.debugPlaceholder);
    expect(support.isPlaceholder, isTrue);
    expect(support.isAvailable, isTrue);
    expect(support.address, AppConfig.debugSupportEmailPlaceholder);
    expect(support.uri?.scheme, 'mailto');
    expect(support.uri?.path, AppConfig.debugSupportEmailPlaceholder);
    expect(support.uri?.query, contains('%20'));
  });

  test('release menandai kebijakan privasi dan bantuan belum tersedia saat kosong', () {
    final policy = AppConfig.resolvePrivacyPolicy('   ', release: true);
    expect(policy.status, LinkStatus.unavailable);
    expect(policy.isAvailable, isFalse);
    expect(policy.uri, isNull);
    expect(policy.address, isNull);

    final support = AppConfig.resolveSupportEmail('', release: true);
    expect(support.status, LinkStatus.unavailable);
    expect(support.isAvailable, isFalse);
    expect(support.uri, isNull);
    expect(support.address, isNull);
  });

  test('resolusi kebijakan privasi menerima HTTPS di release dan menolak skema tidak aman', () {
    final configured = AppConfig.resolvePrivacyPolicy('  https://tampt.example.com/privasi  ', release: true);
    expect(configured.status, LinkStatus.configured);
    expect(configured.address, 'https://tampt.example.com/privasi');
    expect(configured.uri, Uri.parse('https://tampt.example.com/privasi'));

    expect(AppConfig.resolvePrivacyPolicy('http://127.0.0.1:8080/privasi', release: false).status, LinkStatus.configured);
    expect(AppConfig.resolvePrivacyPolicy('http://tampt.example.com/privasi', release: true).status, LinkStatus.unavailable);
    for (final invalid in [
      'javascript:alert(1)',
      'ftp://tampt.example.com/privasi',
      'https://',
      'https://user@tampt.example.com/privasi',
      'https://tampt.example.com/dengan spasi',
    ]) {
      expect(AppConfig.resolvePrivacyPolicy(invalid, release: false).status, LinkStatus.unavailable, reason: invalid);
      expect(AppConfig.resolvePrivacyPolicy(invalid, release: true).status, LinkStatus.unavailable, reason: invalid);
    }
  });

  test('resolusi email dukungan menerima email polos maupun awalan mailto dan menolak format rusak', () {
    for (final raw in ['tim@tampt.example.com', '  mailto:tim@tampt.example.com  ']) {
      final resolved = AppConfig.resolveSupportEmail(raw, release: true);
      expect(resolved.status, LinkStatus.configured);
      expect(resolved.address, 'tim@tampt.example.com');
      expect(resolved.uri?.scheme, 'mailto');
      expect(resolved.uri?.path, 'tim@tampt.example.com');
      expect(resolved.uri?.query, 'subject=Bantuan%20Tampt');
    }

    for (final invalid in [
      'bukan-email',
      'tanpa-domain@localhost',
      'dua..titik@tampt.example.com',
      'tim@tampt.example.com?subject=inject',
      'tim@tampt.example.com\ncc:lain@example.com',
    ]) {
      expect(AppConfig.resolveSupportEmail(invalid, release: false).status, LinkStatus.unavailable, reason: invalid);
      expect(AppConfig.resolveSupportEmail(invalid, release: true).status, LinkStatus.unavailable, reason: invalid);
    }
  });
}
