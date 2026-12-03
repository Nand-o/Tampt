import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tampt/app_services.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/data/session_repository.dart';
import 'package:tampt/data/settings_store.dart';
import 'package:tampt/features/session/result_view.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';

/// Animasi Titik Susun berulang, jadi gunakan pump berdurasi alih-alih pumpAndSettle.
Future<void> settle(WidgetTester t, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

class _RetryableDraftSettings extends SettingsStore {
  _RetryableDraftSettings(super.preferences);

  bool failRemoval = true;

  @override
  Future<void> clearHomeDraft() async {
    if (failRemoval) throw StateError('Gagal menghapus draf uji');
    await super.clearHomeDraft();
  }
}

Future<void> _seedHistory(SessionStore sessions) async {
  final now = DateTime(2026, 12, 3);
  await sessions.save(
    Session(
      id: 'sesi-uji',
      initialInput: 'Latihan graf',
      purpose: Purpose.auto,
      depth: Depth.balanced,
      status: SessionStatus.draft,
      revision: 0,
      createdAt: now,
      updatedAt: now,
    ),
    allowCreate: true,
  );
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('input kosong mendapat umpan balik tanpa request', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    await t.pumpWidget(testApp(await testServices(api)));
    await settle(t);
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.text('Tulis dulu idemu, atau pilih salah satu contoh.'), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('alur utama: pemberitahuan data, klarifikasi, hasil, salin', (t) async {
    setPhoneSize(t);
    String? clipboard;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
      return null;
    });
    final api = ScriptedApi((r) => r.turns.isEmpty
        ? question(r, options: const ['Penjelasan konsep dasar', 'Latihan soal dan pembahasan'])
        : result(r, prompt: 'Tujuan\nSiapkan latihan INNER JOIN.'));
    await t.pumpWidget(testApp(await testServices(api)));
    await settle(t);

    await t.tap(find.text('Latihan JOIN untuk kuis'));
    await settle(t);
    await t.tap(find.text('Lanjut'));
    await settle(t);

    // DATA-01 tampil sebelum panggilan model pertama.
    expect(find.text('Sebelum menyusun'), findsOneWidget);
    expect(api.requests, isEmpty);
    await t.tap(find.text('Lanjutkan'));
    await settle(t, 20);

    expect(api.requests.single.initialInput, 'Bantu aku belajar JOIN buat kuis.');
    expect(api.requests.single.purpose, Purpose.auto);
    expect(api.requests.single.depth, Depth.balanced);
    expect(find.text('Pertanyaan 1?'), findsOneWidget);
    expect(find.text('Pertanyaan 1 · hingga 3'), findsOneWidget);

    await t.tap(find.text('Latihan soal dan pembahasan'));
    await settle(t);
    await t.tap(find.text('Lanjut'));
    await settle(t, 20);

    expect(api.requests.last.turns.single.answer, 'Latihan soal dan pembahasan');
    expect(find.text('Siap digunakan'), findsOneWidget);
    await t.tap(find.text('Salin prompt'));
    await settle(t);
    expect(clipboard, 'Tujuan\nSiapkan latihan INNER JOIN.');
    expect(find.text('Prompt disalin'), findsOneWidget);
  });

  testWidgets('hasil perlu dilengkapi menampilkan isian dan status berubah setelah diedit', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi((r) => result(r,
        prompt: 'Ringkas teks sumber.\n\nTeks sumber\n[[TEKS_SUMBER]]',
        unresolved: const [Unresolved(field: 'source_text', label: 'Teks', placeholder: '[[TEKS_SUMBER]]')]));
    await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Rangkum teks jadi lima poin');
    await t.tap(find.text('Lanjut'));
    await settle(t, 20);

    expect(find.text('Perlu dilengkapi'), findsOneWidget);
    expect(find.text('1 bagian masih kosong. Lengkapi sekarang atau setelah menyalin.'), findsOneWidget);

    await t.tap(find.text('Edit'));
    await settle(t);
    final editor = t.widget<TextField>(find.byType(TextField).last);
    (editor.controller as PlaceholderTextController).text = 'Ringkas teks sumber.\n\nTeks sumber\nIni teksnya.';
    await settle(t, 6);
    expect(find.text('Siap digunakan'), findsOneWidget);
  });

  testWidgets('kegagalan jaringan mempertahankan draf dan bisa dicoba lagi', (t) async {
    setPhoneSize(t);
    var fail = true;
    final api = ScriptedApi((r) {
      if (fail) throw const ApiException(ApiFailureKind.offline, 'OFFLINE', 'x');
      return result(r);
    });
    await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
    await settle(t);
    await t.enterText(find.byType(TextField).first, 'Bantu aku belajar');
    await t.tap(find.text('Lanjut'));
    await settle(t, 20);
    expect(find.text('Gangguan koneksi'), findsOneWidget);
    fail = false;
    await t.tap(find.text('Coba lagi'));
    await settle(t, 20);
    expect(find.text('Siap digunakan'), findsOneWidget);
    expect(api.requests.map((r) => r.requestId).toSet().length, 2);
  });

  testWidgets('riwayat kosong lalu terisi setelah sesi, dan bisa dihapus', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi((r) => result(r));
    final services = await testServices(api, prefs: {'notice_version': 1});
    await t.pumpWidget(testApp(services));
    await settle(t);
    await t.tap(find.text('Riwayat'));
    await settle(t);
    expect(find.text('Belum ada riwayat'), findsOneWidget);
    await t.tap(find.text('Mulai menyusun'));
    await settle(t);

    await t.enterText(find.byType(TextField).first, 'Ringkas materi normalisasi');
    await t.tap(find.text('Lanjut'));
    await settle(t, 20);
    expect(find.text('Siap digunakan'), findsOneWidget);

    await t.tap(find.byTooltip('Kembali'));
    await settle(t);
    await t.tap(find.text('Riwayat'));
    await settle(t);
    await t.tap(find.byTooltip('Opsi item'));
    await settle(t);
    await t.tap(find.text('Hapus'));
    await settle(t);
    await t.tap(find.text('Batal'));
    await settle(t);
    expect(await services.sessions.list(), hasLength(1));

    await t.tap(find.byTooltip('Opsi item'));
    await settle(t);
    await t.tap(find.text('Hapus'));
    await settle(t);
    await t.tap(find.text('Hapus'));
    await settle(t);
    expect(await services.sessions.list(), isEmpty);
    expect(find.text('Belum ada riwayat'), findsOneWidget);
  });

  testWidgets('hapus semua tersedia untuk draf Beranda saja dan bertahan setelah restart', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    final services = await testServices(api, prefs: {
      'install_id': 'install-uji',
      'notice_version': 1,
      'theme_mode': 'dark',
      'home_purpose': 'learning',
      'home_depth': 'deep',
    });
    await t.pumpWidget(testApp(services));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Draf latihan SQL');
    await t.tap(find.byTooltip('Pengaturan'));
    await settle(t);

    expect(await services.sessions.list(), isEmpty);
    expect(find.text('1 draf di Beranda'), findsOneWidget);
    await t.tap(find.text('Hapus semua draf dan hasil'));
    await settle(t);
    await t.tap(find.text('Hapus semua'));
    await settle(t);
    expect(services.settings.homeDraft, isEmpty);
    await t.tap(find.byTooltip('Kembali'));
    await settle(t);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);

    await t.pumpWidget(const SizedBox.shrink());
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    expect(preferences.containsKey('home_draft'), isFalse);
    final restarted = await SettingsStore.load();
    expect(restarted.installId, 'install-uji');
    expect(restarted.noticeAccepted, isTrue);
    expect(preferences.getString('theme_mode'), 'dark');
    expect(preferences.getString('home_purpose'), 'learning');
    expect(preferences.getString('home_depth'), 'deep');
    await t.pumpWidget(testApp(AppServices(settings: restarted, sessions: services.sessions, api: api)));
    await settle(t);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(api.requests, isEmpty);
  });

  testWidgets('konfirmasi hapus semua menghitung sesi dan draf Beranda', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    final services = await testServices(api, prefs: {'home_draft': 'Draf belum dikirim'});
    await _seedHistory(services.sessions);
    await t.pumpWidget(testApp(services));
    await settle(t);
    await t.tap(find.byTooltip('Pengaturan'));
    await settle(t);
    expect(find.text('1 item + 1 draf di Beranda'), findsOneWidget);
    await t.tap(find.text('Hapus semua draf dan hasil'));
    await settle(t);
    expect(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.textContaining('1 item + 1 draf di Beranda'),
    ), findsOneWidget);
    await t.tap(find.text('Batal'));
    await settle(t);
    expect(await services.sessions.list(), hasLength(1));
    expect(services.settings.homeDraft, 'Draf belum dikirim');

    await t.tap(find.text('Hapus semua draf dan hasil'));
    await settle(t);
    await t.tap(find.text('Hapus semua'));
    await settle(t);
    expect(await services.sessions.list(), isEmpty);
    expect(services.settings.homeDraft, isEmpty);
  });

  testWidgets('hapus semua dapat dicoba lagi setelah gagal menghapus draf', (t) async {
    setPhoneSize(t);
    SharedPreferences.setMockInitialValues({'home_draft': 'Draf latihan graf'});
    final settings = _RetryableDraftSettings(await SharedPreferences.getInstance());
    final sessions = MemorySessionStore();
    await _seedHistory(sessions);
    final api = ScriptedApi(untilLimit);
    await t.pumpWidget(testApp(AppServices(settings: settings, sessions: sessions, api: api)));
    await settle(t);
    await t.tap(find.byTooltip('Pengaturan'));
    await settle(t);
    await t.tap(find.text('Hapus semua draf dan hasil'));
    await settle(t);
    await t.tap(find.text('Hapus semua'));
    await settle(t);

    expect(find.text('Gagal menghapus data lokal.'), findsOneWidget);
    expect(find.text('1 draf di Beranda'), findsOneWidget);
    expect(await sessions.list(), isEmpty);
    expect(settings.homeDraft, 'Draf latihan graf');
    settings.failRemoval = false;
    await t.tap(find.text('Coba lagi'));
    await settle(t);
    await t.tap(find.text('Hapus semua'));
    await settle(t);
    expect(settings.homeDraft, isEmpty);
  });
}
