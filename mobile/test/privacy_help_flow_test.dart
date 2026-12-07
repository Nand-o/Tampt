import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tampt/core/config.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/features/settings/privacy_help_screen.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';

Future<void> _settle(WidgetTester t, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pump();
  await t.tap(finder);
  await _settle(t);
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('WF-T10: Nanti saja dan Batal menjaga draf tanpa panggilan compose', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    final services = await testServices(api);
    const idea = 'Bantu aku belajar JOIN buat kuis.';
    await t.pumpWidget(testApp(services));
    await _settle(t);

    await t.enterText(find.byType(TextField), idea);
    await _tap(t, find.text('Lanjut'));
    expect(find.text('Sebelum menyusun'), findsOneWidget);
    expect(api.requests, isEmpty);

    // Nanti saja mempertahankan teks di composer dan SharedPreferences.
    await _tap(t, find.text('Nanti saja'));
    expect(find.text('Sebelum menyusun'), findsNothing);
    expect(api.requests, isEmpty);
    expect(services.settings.noticeAccepted, isFalse);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, idea);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('home_draft'), idea);

    // Tombol kembali Android (Batal) juga menjaga draf dan menunda compose.
    await _tap(t, find.text('Lanjut'));
    expect(find.text('Sebelum menyusun'), findsOneWidget);
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('Sebelum menyusun'), findsNothing);
    expect(api.requests, isEmpty);
    expect(services.settings.noticeAccepted, isFalse);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, idea);

    // Setelah Lanjutkan, notice tersimpan dan compose berjalan sekali.
    await _tap(t, find.text('Lanjut'));
    await _tap(t, find.text('Lanjutkan'));
    await _settle(t, 12);
    expect(services.settings.noticeAccepted, isTrue);
    expect(api.requests, hasLength(1));
    expect(api.requests.single.initialInput, idea);
    expect(find.text('Pertanyaan 1?'), findsOneWidget);
  });

  testWidgets('kenaikan versi notice memunculkan DATA-01 lagi sebelum compose dari Beranda', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(result);
    final services = await testServices(
      api,
      prefs: {'notice_version': 1},
      requiredNoticeVersion: 2,
    );
    await t.pumpWidget(testApp(services));
    await _settle(t);

    await t.enterText(find.byType(TextField), 'Latihan normalisasi tabel');
    await _tap(t, find.text('Lanjut'));
    expect(find.text('Sebelum menyusun'), findsOneWidget);
    expect(api.requests, isEmpty);

    await _tap(t, find.text('Nanti saja'));
    expect(services.settings.acceptedNoticeVersion, 1);
    expect(api.requests, isEmpty);

    await _tap(t, find.text('Lanjut'));
    await _tap(t, find.text('Lanjutkan'));
    await _settle(t, 12);
    expect(services.settings.acceptedNoticeVersion, 2);
    expect(api.requests, hasLength(1));
    expect(find.text('Siap digunakan'), findsOneWidget);

    // Sesi kedua pada versi yang sama tidak memunculkan DATA-01 lagi.
    await _tap(t, find.byTooltip('Kembali'));
    await t.enterText(find.byType(TextField), 'Latihan indeks basis data');
    await _tap(t, find.text('Lanjut'));
    await _settle(t, 12);
    expect(find.text('Sebelum menyusun'), findsNothing);
    expect(api.requests, hasLength(2));
  });

  testWidgets('kenaikan versi notice tetap menjaga draf Riwayat tetapi tidak menghalangi hasil lokal', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(result);
    final services = await testServices(
      api,
      prefs: {'notice_version': 1},
      requiredNoticeVersion: 2,
    );
    final now = DateTime(2026, 12, 5);
    await services.sessions.save(
      Session(
        id: 'hasil-lama',
        initialInput: 'Ringkasan graf tersimpan',
        purpose: Purpose.learning,
        depth: Depth.balanced,
        status: SessionStatus.completed,
        revision: 0,
        createdAt: now,
        updatedAt: now.add(const Duration(minutes: 1)),
        generatedResult: const ComposeResult(prompt: 'Prompt tersimpan.', readiness: Readiness.ready),
      ),
      allowCreate: true,
    );
    await services.sessions.save(
      Session(
        id: 'draf-lama',
        initialInput: 'Draf latihan pohon biner',
        purpose: Purpose.learning,
        depth: Depth.balanced,
        status: SessionStatus.draft,
        revision: 0,
        createdAt: now,
        updatedAt: now,
      ),
      allowCreate: true,
    );

    await t.pumpWidget(testApp(services));
    await _settle(t);
    await _tap(t, find.text('Riwayat'));

    // Hasil selesai tetap bisa dibuka tanpa persetujuan ulang atau jaringan.
    await _tap(t, find.text('Ringkasan graf tersimpan'));
    expect(find.text('Siap digunakan'), findsOneWidget);
    expect(find.text('Sebelum menyusun'), findsNothing);
    expect(api.requests, isEmpty);

    await _tap(t, find.byTooltip('Kembali'));
    await _tap(t, find.text('Draf latihan pohon biner'));
    expect(find.text('Draf tersimpan'), findsOneWidget);
    await _tap(t, find.text('Lanjut'));
    expect(find.text('Sebelum menyusun'), findsOneWidget);
    expect(api.requests, isEmpty);

    await _tap(t, find.text('Nanti saja'));
    expect(find.text('Draf tersimpan'), findsOneWidget);
    expect(api.requests, isEmpty);

    await _tap(t, find.text('Lanjut'));
    await _tap(t, find.text('Lanjutkan'));
    await _settle(t, 12);
    expect(services.settings.acceptedNoticeVersion, 2);
    expect(api.requests, hasLength(1));
    expect(find.text('Siap digunakan'), findsOneWidget);
  });

  testWidgets('DATA-01 membuka tautan kebijakan via url_launcher dan menyediakan fallback salin saat gagal', (t) async {
    setPhoneSize(t);
    const policyUrl = 'https://kelompok8.example.com/tampt/privasi';
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    final launcher = FakeLinkLauncher(result: false);
    final api = ScriptedApi(result);
    final services = await testServices(
      api,
      links: TamptLinks.fromConfig(privacyPolicyUrl: policyUrl, supportEmail: 'tim@kelompok8.example.com', release: true),
      linkLauncher: launcher,
    );
    await t.pumpWidget(testApp(services));
    await _settle(t);

    await t.enterText(find.byType(TextField), 'Bantu aku belajar JOIN buat kuis.');
    await _tap(t, find.text('Lanjut'));
    expect(find.text('Sebelum menyusun'), findsOneWidget);

    await _tap(t, find.text('Baca kebijakan privasi'));
    expect(launcher.opened, [Uri.parse(policyUrl)]);
    expect(find.byType(ExternalLinkFallbackPanel), findsOneWidget);
    expect(find.text(policyUrl), findsOneWidget);

    await _tap(t, find.text('Salin alamat'));
    expect(copied, policyUrl);
    expect(find.text('Alamat disalin'), findsOneWidget);

    launcher.result = true;
    await _tap(t, find.text('Coba buka lagi'));
    expect(launcher.opened, hasLength(2));
    expect(find.byType(ExternalLinkFallbackPanel), findsNothing);
    expect(api.requests, isEmpty);
  });

  testWidgets('SET-04 melalui Pengaturan membuka kebijakan/bantuan, fallback saat gagal, dan menyalin alamat', (t) async {
    setPhoneSize(t);
    const policyUrl = 'https://kelompok8.example.com/tampt/privasi';
    const supportEmail = 'dukungan@kelompok8.example.com';
    final copied = <String>[];
    var failClipboard = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        if (failClipboard) throw PlatformException(code: 'uji-clipboard');
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });

    final launcher = FakeLinkLauncher(result: true);
    final services = await testServices(
      ScriptedApi(result),
      links: TamptLinks.fromConfig(privacyPolicyUrl: policyUrl, supportEmail: supportEmail, release: true),
      linkLauncher: launcher,
    );
    await t.pumpWidget(testApp(services));
    await _settle(t);

    await _tap(t, find.byTooltip('Pengaturan'));
    await _tap(t, find.text('Privasi & bantuan').last);

    expect(find.byType(PrivacyHelpScreen), findsOneWidget);
    expect(find.text('Data lokal di perangkat'), findsOneWidget);
    expect(find.text('Pemrosesan AI'), findsOneWidget);
    expect(find.text('Laporan keluaran'), findsOneWidget);
    expect(find.textContaining('server Tampt'), findsOneWidget);
    expect(find.textContaining('model Gemini'), findsOneWidget);
    expect(find.textContaining('secara eksplisit'), findsOneWidget);
    await t.scrollUntilVisible(find.text(supportEmail), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text(policyUrl), findsOneWidget);
    expect(find.text(supportEmail), findsOneWidget);

    // Pembukaan berhasil untuk kebijakan dan email bantuan.
    await _tap(t, find.text('Baca kebijakan privasi lengkap'));
    await _tap(t, find.text('Hubungi dukungan Kelompok 8'));
    expect(launcher.opened.first, Uri.parse(policyUrl));
    expect(launcher.opened.last.scheme, 'mailto');
    expect(launcher.opened.last.path, supportEmail);
    expect(find.byType(ExternalLinkFallbackPanel), findsNothing);

    // Pembukaan gagal memunculkan fallback alamat yang bisa disalin.
    launcher.result = false;
    await _tap(t, find.text('Baca kebijakan privasi lengkap'));
    expect(find.byType(ExternalLinkFallbackPanel), findsOneWidget);
    expect(find.textContaining('Tautan kebijakan privasi belum bisa dibuka'), findsOneWidget);
    await _tap(t, find.text('Salin alamat'));
    expect(copied.last, policyUrl);
    expect(find.text('Alamat disalin'), findsOneWidget);

    // Bantuan gagal -> fallback menampilkan email dan gagal clipboard memberi pesan error.
    await _tap(t, find.text('Hubungi dukungan Kelompok 8'));
    expect(find.textContaining('Aplikasi email belum bisa dibuka'), findsOneWidget);
    failClipboard = true;
    await _tap(t, find.text('Salin alamat'));
    expect(find.text('Alamat belum tersalin. Coba lagi.'), findsOneWidget);

    failClipboard = false;
    await _tap(t, find.text('Salin alamat'));
    expect(copied.last, supportEmail);
    expect(find.text('Alamat disalin'), findsOneWidget);

    // Tombol salin langsung pada baris juga menyalin alamat persis.
    await _tap(t, find.byTooltip('Salin alamat kebijakan privasi'));
    expect(copied.last, policyUrl);
    await _tap(t, find.byTooltip('Salin email dukungan'));
    expect(copied.last, supportEmail);
  });

  testWidgets('konfigurasi kosong menampilkan placeholder jelas di debug dan Belum tersedia di release', (t) async {
    setPhoneSize(t);
    final debugLauncher = FakeLinkLauncher(result: false);
    final debugServices = await testServices(
      ScriptedApi(result),
      links: TamptLinks.fromConfig(privacyPolicyUrl: '', supportEmail: '', release: false),
      linkLauncher: debugLauncher,
    );
    await t.pumpWidget(testApp(debugServices));
    await _settle(t);

    await t.enterText(find.byType(TextField), 'Latihan graf');
    await _tap(t, find.text('Lanjut'));
    expect(find.text('Placeholder uji (debug)'), findsOneWidget);
    await _tap(t, find.text('Nanti saja'));

    await _tap(t, find.byTooltip('Pengaturan'));
    await _tap(t, find.text('Privasi & bantuan').last);
    expect(find.text('Placeholder uji (debug) · ${AppConfig.debugPrivacyPolicyPlaceholder}'), findsOneWidget);
    expect(find.text('Placeholder uji (debug) · ${AppConfig.debugSupportEmailPlaceholder}'), findsOneWidget);
    await _tap(t, find.text('Baca kebijakan privasi lengkap'));
    expect(find.text('Placeholder uji (debug), bukan alamat resmi tim.'), findsOneWidget);

    // Mode release tanpa konfigurasi: tampilkan Belum tersedia tanpa memanggil url_launcher.
    await t.pumpWidget(const SizedBox.shrink());
    final releaseLauncher = FakeLinkLauncher(result: true);
    final releaseServices = await testServices(
      ScriptedApi(result),
      links: TamptLinks.fromConfig(privacyPolicyUrl: '', supportEmail: '', release: true),
      linkLauncher: releaseLauncher,
    );
    await t.pumpWidget(testApp(releaseServices));
    await _settle(t);

    await t.enterText(find.byType(TextField), 'Latihan graf');
    await _tap(t, find.text('Lanjut'));
    expect(find.text('Belum tersedia'), findsOneWidget);
    await _tap(t, find.text('Baca kebijakan privasi'));
    expect(releaseLauncher.opened, isEmpty);
    expect(find.textContaining('Tautan kebijakan privasi belum tersedia pada build ini'), findsOneWidget);
    await _tap(t, find.text('Nanti saja'));

    await _tap(t, find.byTooltip('Pengaturan'));
    await _tap(t, find.text('Privasi & bantuan').last);
    expect(find.text('Belum tersedia'), findsNWidgets(2));
    expect(find.byTooltip('Salin alamat kebijakan privasi'), findsNothing);
    expect(find.byTooltip('Salin email dukungan'), findsNothing);
    await _tap(t, find.text('Baca kebijakan privasi lengkap'));
    expect(releaseLauncher.opened, isEmpty);
    expect(find.textContaining('Tautan kebijakan privasi belum tersedia pada build ini'), findsOneWidget);
    await _tap(t, find.text('Hubungi dukungan Kelompok 8'));
    expect(releaseLauncher.opened, isEmpty);
    expect(find.text('Kontak bantuan belum tersedia pada build ini.'), findsOneWidget);
  });
}
