import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/features/session/result_view.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';

/// Animasi Titik Susun berulang, jadi gunakan pump berdurasi alih-alih pumpAndSettle.
Future<void> settle(WidgetTester t, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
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

    expect((await services.sessions.list()).length, 1);
    await services.sessions.deleteAll();
    expect(await services.sessions.list(), isEmpty);
  });
}
