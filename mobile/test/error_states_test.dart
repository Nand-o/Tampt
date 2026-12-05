import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/core/widgets/controls.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/features/session/status_views.dart';
import 'package:tampt/features/settings/privacy_help_screen.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';

Future<void> _settle(WidgetTester t, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _submitIdea(WidgetTester t, String idea) async {
  await t.enterText(find.byType(TextField).first, idea);
  await t.tap(find.text('Lanjut'));
  await _settle(t, 12);
}

void main() {
  setUpAll(loadAppFonts);

  test('formatRetryLocalTime menghitung waktu lokal HH.mm dan membulatkan naik pada menit sama', () {
    expect(
      ErrorView.formatRetryLocalTime(DateTime(2026, 12, 5, 14, 28, 30), const Duration(seconds: 90)),
      '14.30',
    );
    expect(
      ErrorView.formatRetryLocalTime(DateTime(2026, 12, 5, 14, 29, 10), const Duration(seconds: 30)),
      '14.30',
    );
    expect(
      ErrorView.formatRetryLocalTime(DateTime(2026, 12, 5, 23, 55, 0), const Duration(minutes: 10)),
      '00.05',
    );
  });

  group('ERR-01: membedakan offline, timeout, dan gangguan server (5xx)', () {
    final cases = <(String, ApiException, String, String)>[
      (
        'OFFLINE',
        const ApiException(ApiFailureKind.offline, 'OFFLINE', 'Tidak ada koneksi ke server.'),
        'Gangguan koneksi',
        'Koneksi terputus. Idemu tetap tersimpan di HP ini.',
      ),
      (
        'CLIENT_TIMEOUT',
        const ApiException(ApiFailureKind.timeout, 'CLIENT_TIMEOUT', 'Server terlalu lama merespons.'),
        'Terlalu lama',
        'Penyusunan terlalu lama. Idemu tetap tersimpan.',
      ),
      (
        'MODEL_TIMEOUT',
        const ApiException(ApiFailureKind.timeout, 'MODEL_TIMEOUT', 'Model terlalu lama merespons. Coba lagi.'),
        'Terlalu lama',
        'Penyusunan terlalu lama. Idemu tetap tersimpan.',
      ),
      (
        'MODEL_INVALID_OUTPUT',
        const ApiException(ApiFailureKind.model, 'MODEL_INVALID_OUTPUT', 'Model memberi jawaban yang tidak lengkap.'),
        'Hasil belum lengkap',
        'Model memberi jawaban yang tidak lengkap. Idemu tetap tersimpan.',
      ),
      (
        'MODEL_UNAVAILABLE',
        const ApiException(ApiFailureKind.model, 'MODEL_UNAVAILABLE', 'Layanan model sedang tidak tersedia.'),
        'Hasil belum lengkap',
        'Layanan sedang bermasalah. Idemu tetap tersimpan.',
      ),
      (
        'BAD_RESPONSE',
        ApiException.badResponse,
        'Gangguan respons',
        'Respons server tidak valid. Coba lagi.',
      ),
    ];

    for (final (code, failure, title, message) in cases) {
      testWidgets('kode $code menampilkan judul, pesan spesifik, dan Coba lagi berhasil', (t) async {
        setPhoneSize(t);
        var shouldFail = true;
        final api = ScriptedApi((req) {
          if (shouldFail) throw failure;
          return result(req);
        });
        await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
        await _settle(t);

        await _submitIdea(t, 'Latihan graf untuk kuis');
        expect(find.text(title), findsOneWidget);
        expect(find.text(message), findsOneWidget);
        expect(find.widgetWithText(PrimaryButton, 'Coba lagi'), findsOneWidget);

        shouldFail = false;
        await t.tap(find.text('Coba lagi'));
        await _settle(t, 12);
        expect(find.text('Siap digunakan'), findsOneWidget);
        expect(api.requests, hasLength(2));
        expect(api.requests.first.requestId, isNot(api.requests.last.requestId));
      });
    }
  });

  group('ERR-02: RATE_LIMITED menampilkan jam lokal dari Retry-After atau fallback', () {
    testWidgets('RATE_LIMITED dengan Retry-After menampilkan waktu lokal stabil dan tidak bergeser', (t) async {
      setPhoneSize(t);
      var currentTime = DateTime(2026, 12, 5, 14, 28, 30);
      final api = ScriptedApi(
        (_) => throw const ApiException(
          ApiFailureKind.quota,
          'RATE_LIMITED',
          'Batas pemakaian hari ini tercapai.',
          retryAfter: Duration(seconds: 90),
        ),
      );
      final services = await testServices(
        api,
        prefs: {'notice_version': 1},
        clock: () => currentTime,
      );
      await t.pumpWidget(testApp(services));
      await _settle(t);

      await _submitIdea(t, 'Latihan SQL');
      expect(find.text('Batas kuota'), findsOneWidget);
      expect(find.text('Batas penyusunan tercapai. Coba lagi pukul 14.30.'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Coba lagi'), findsOneWidget);
      expect(find.text('Buka Riwayat'), findsOneWidget);

      // Perubahan jam setelah layar tampil tidak menggeser jam target yang sudah dihitung.
      currentTime = DateTime(2026, 12, 5, 14, 35, 0);
      await services.settings.setThemeMode(ThemeMode.dark);
      await _settle(t);
      expect(find.text('Batas penyusunan tercapai. Coba lagi pukul 14.30.'), findsOneWidget);
    });

    testWidgets('RATE_LIMITED tanpa Retry-After menampilkan pesan fallback', (t) async {
      setPhoneSize(t);
      final api = ScriptedApi(
        (_) => throw const ApiException(
          ApiFailureKind.quota,
          'RATE_LIMITED',
          'Batas pemakaian hari ini tercapai.',
        ),
      );
      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await _settle(t);

      await _submitIdea(t, 'Latihan SQL');
      expect(find.text('Batas kuota'), findsOneWidget);
      expect(find.text('Batas penyusunan tercapai. Coba lagi nanti.'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Coba lagi'), findsOneWidget);
    });
  });

  group('ERR-03: INVALID_INPUT, CONTENT_BLOCKED, dan PAYLOAD_TOO_LARGE membuka composer utuh', () {
    for (final (code, failure, title, expectedMessage) in const [
      (
        'INVALID_INPUT',
        ApiException(ApiFailureKind.invalid, 'INVALID_INPUT', 'Periksa kembali isi permintaanmu.'),
        'Permintaan tidak valid',
        'Periksa kembali isi permintaanmu.',
      ),
      (
        'CONTENT_BLOCKED',
        ApiException(ApiFailureKind.blocked, 'CONTENT_BLOCKED', 'Permintaan diblokir.'),
        'Permintaan ditolak',
        'Permintaan ini belum bisa diproses. Ubah idemu, lalu coba lagi.',
      ),
      (
        'PAYLOAD_TOO_LARGE',
        ApiException(ApiFailureKind.invalid, 'PAYLOAD_TOO_LARGE', 'Ukuran permintaan melebihi batas.'),
        'Permintaan terlalu besar',
        'Ukuran permintaan melebihi batas.',
      ),
    ]) {
      testWidgets('kode $code menawarkan Ubah permintaan dengan teks utuh lalu bisa dilanjutkan', (t) async {
        setPhoneSize(t);
        const originalIdea = 'Buat contoh latihan SQL dengan 3 tabel khusus';
        const revisedIdea = 'Buat contoh latihan SQL INNER JOIN dasar';
        var blocked = true;
        final api = ScriptedApi((req) {
          if (blocked) throw failure;
          return result(req);
        });
        await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
        await _settle(t);

        await _submitIdea(t, originalIdea);
        expect(find.text(title), findsOneWidget);
        expect(find.text(expectedMessage), findsOneWidget);
        expect(find.widgetWithText(PrimaryButton, 'Ubah permintaan'), findsOneWidget);

        await t.tap(find.text('Ubah permintaan'));
        await _settle(t);
        final editor = find.byType(TextField);
        expect(t.widget<TextField>(editor).controller!.text, originalIdea);

        await t.enterText(editor, revisedIdea);
        await _settle(t);
        await t.tap(find.text('Simpan'));
        await _settle(t);
        expect(find.text('Draf tersimpan'), findsOneWidget);
        expect(find.text(revisedIdea), findsOneWidget);

        blocked = false;
        await t.tap(find.text('Lanjut'));
        await _settle(t, 12);
        expect(find.text('Siap digunakan'), findsOneWidget);
        expect(api.requests.last.initialInput, revisedIdea);
      });
    }
  });

  testWidgets('ERR-04: APP_CHECK_REQUIRED menampilkan Coba lagi dan Bantuan yang membuka SET-04', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(
      (_) => throw const ApiException(
        ApiFailureKind.access,
        'APP_CHECK_REQUIRED',
        'Akses aplikasi belum terverifikasi.',
      ),
    );
    await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
    await _settle(t);

    await _submitIdea(t, 'Latihan graf');
    expect(find.text('Akses belum terverifikasi'), findsOneWidget);
    expect(find.text('Tampt belum bisa memverifikasi aplikasi ini.'), findsOneWidget);
    expect(find.widgetWithText(PrimaryButton, 'Coba lagi'), findsOneWidget);
    expect(find.text('Bantuan'), findsOneWidget);

    await t.tap(find.text('Bantuan'));
    await _settle(t);
    expect(find.byType(PrivacyHelpScreen), findsOneWidget);
    expect(find.text('Privasi & bantuan'), findsOneWidget);

    await t.tap(find.byTooltip('Kembali'));
    await _settle(t);
    expect(find.text('Akses belum terverifikasi'), findsOneWidget);
  });

  testWidgets('GENERATION_DISABLED menampilkan pesan khusus sementara Riwayat, edit, dan salin tetap berfungsi',
      (t) async {
    setPhoneSize(t);
    String? clipboard;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
      return null;
    });
    final api = ScriptedApi(
      (_) => throw const ApiException(
        ApiFailureKind.disabled,
        'GENERATION_DISABLED',
        'Penyusunan sedang dihentikan sementara.',
      ),
    );
    final services = await testServices(api, prefs: {'notice_version': 1});
    final now = DateTime(2026, 12, 5, 10, 0);
    await services.sessions.save(
      Session(
        id: 'hasil-tersimpan',
        initialInput: 'Latihan normalisasi 3NF',
        purpose: Purpose.learning,
        purposeResolved: ResolvedPurpose.learning,
        depth: Depth.balanced,
        status: SessionStatus.completed,
        revision: 0,
        createdAt: now,
        updatedAt: now,
        generatedResult: const ComposeResult(
          prompt: 'Buat tiga soal normalisasi sampai 3NF.',
          readiness: Readiness.ready,
        ),
      ),
      allowCreate: true,
    );

    await t.pumpWidget(testApp(services));
    await _settle(t);

    await _submitIdea(t, 'Permintaan baru saat generasi mati');
    expect(find.text('Sedang dihentikan'), findsOneWidget);
    expect(
      find.text(
        'Penyusunan prompt sedang dihentikan sementara oleh server. '
        'Riwayat, editor, dan salin prompt tetap bisa digunakan.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(PrimaryButton, 'Buka Riwayat'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(api.requests, hasLength(1));

    await t.tap(find.text('Buka Riwayat'));
    await _settle(t);
    await t.tap(find.text('Latihan normalisasi 3NF'));
    await _settle(t);
    expect(find.text('Siap digunakan'), findsOneWidget);

    await t.tap(find.text('Edit'));
    await t.pump();
    const edited = 'Buat lima soal normalisasi sampai BCNF.';
    final editor = t.widget<TextField>(find.byType(TextField)).controller!;
    editor.text = edited;
    await t.pump(const Duration(milliseconds: 550));
    expect((await services.sessions.get('hasil-tersimpan'))!.currentPrompt, edited);

    await t.tap(find.text('Salin prompt'));
    await _settle(t);
    expect(clipboard, edited);
    expect(find.text('Prompt disalin'), findsOneWidget);
    expect(api.requests, hasLength(1));
  });

  testWidgets('ERR-05: sesi dengan aksi tertunda menawarkan Coba lagi dan Nanti tanpa mengirim otomatis', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(result);
    final services = await testServices(api, prefs: {'notice_version': 1});
    final now = DateTime(2026, 12, 5, 11, 0);
    await services.sessions.save(
      Session(
        id: 'sesi-tertunda',
        initialInput: 'Latihan traversal pohon',
        purpose: Purpose.learning,
        depth: Depth.balanced,
        status: SessionStatus.draft,
        revision: 0,
        pendingAction: const PendingAction(intent: ComposeIntent.next),
        createdAt: now,
        updatedAt: now,
      ),
      allowCreate: true,
    );

    await t.pumpWidget(testApp(services));
    await _settle(t);
    await t.tap(find.text('Riwayat'));
    await _settle(t);
    await t.tap(find.text('Latihan traversal pohon'));
    await _settle(t);

    expect(find.text('Penyusunan terakhir belum selesai.'), findsOneWidget);
    expect(find.text('Idemu dan jawaban yang tersimpan akan dipakai saat kamu mencoba lagi.'), findsOneWidget);
    expect(find.text('Idemu, jawaban, dan pengaturan tetap tersimpan di HP ini.'), findsOneWidget);
    expect(find.widgetWithText(PrimaryButton, 'Coba lagi'), findsOneWidget);
    expect(find.text('Nanti'), findsOneWidget);
    expect(api.requests, isEmpty);

    await t.tap(find.text('Nanti'));
    await _settle(t);
    expect(find.text('Latihan traversal pohon'), findsOneWidget);
    expect(api.requests, isEmpty);

    await t.tap(find.text('Latihan traversal pohon'));
    await _settle(t);
    await t.tap(find.text('Coba lagi'));
    await _settle(t, 12);
    expect(find.text('Siap digunakan'), findsOneWidget);
    expect(api.requests, hasLength(1));
  });
}
