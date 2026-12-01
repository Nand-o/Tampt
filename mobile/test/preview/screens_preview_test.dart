@Tags(['preview'])
library;

// Render layar ke PNG untuk dibandingkan dengan Figma (bukan golden test regresi).
// Jalankan: flutter test test/preview --update-goldens   → hasil di build/previews/
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';

import '../support/fakes.dart';
import '../support/test_app.dart';

Future<void> frames(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> shot(WidgetTester t, String name) async {
  await frames(t, 4);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/previews/$name.png'));
}

ComposeResponse clarify(ComposeRequest r) => ComposeResponse(
      requestId: r.requestId,
      purposeResolved: ResolvedPurpose.learning,
      question: Question(
        id: 'q${r.turns.length + 1}',
        field: 'output_format_${r.turns.length}',
        text: 'Kamu mau belajar lewat bentuk apa?',
        options: const ['Penjelasan konsep dasar', 'Latihan soal dan pembahasan', 'Ringkasan poin cepat'],
      ),
    );

const prompt = 'Tujuan\nSiapkan latihan SQL tentang INNER JOIN dasar untuk mahasiswa pemula yang sedang '
    'mempersiapkan kuis.\n\nInstruksi\n- Buat dua tabel contoh kecil yang memiliki satu kolom penghubung.\n'
    '- Tulis tiga soal INNER JOIN menggunakan tabel yang sama.\n\nFormat keluaran\n1. Tabel contoh.\n2. Tiga soal.';

void main() {
  setUpAll(loadAppFonts);

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    final prefs = <String, Object>{'notice_version': 1, if (dark) 'theme_mode': 'dark'};

    testWidgets('HOM-01 $suffix', (t) async {
      setPhoneSize(t);
      await t.pumpWidget(testApp(await testServices(ScriptedApi(untilLimit), prefs: prefs)));
      await shot(t, 'hom01_$suffix');
      await t.tap(find.text('Otomatis'));
      await frames(t);
      await shot(t, 'cfg01_$suffix');
    });

    testWidgets('CL-01 $suffix', (t) async {
      setPhoneSize(t);
      final api = ScriptedApi(clarify);
      await t.pumpWidget(testApp(await testServices(api, prefs: prefs)));
      await frames(t);
      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN buat kuis.');
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await t.tap(find.text('Penjelasan konsep dasar'));
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await t.tap(find.text('Latihan soal dan pembahasan'));
      FocusManager.instance.primaryFocus?.unfocus();
      await shot(t, 'cl01_$suffix');
    });

    testWidgets('RES-01 $suffix', (t) async {
      setPhoneSize(t);
      final api = ScriptedApi((r) => result(r, prompt: prompt));
      await t.pumpWidget(testApp(await testServices(api, prefs: prefs)));
      await frames(t);
      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN buat kuis.');
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await shot(t, 'res01_$suffix');
    });

    testWidgets('RES-02 $suffix', (t) async {
      setPhoneSize(t);
      final api = ScriptedApi((r) => result(r,
          prompt: 'Ringkas teks sumber di bawah ini menjadi lima poin singkat dalam bahasa Indonesia. '
              'Gunakan hanya informasi dari teks sumber.\n\nTeks sumber\n[[TEKS_SUMBER]]',
          unresolved: const [Unresolved(field: 'source_text', label: 'Teks', placeholder: '[[TEKS_SUMBER]]')]));
      await t.pumpWidget(testApp(await testServices(api, prefs: prefs)));
      await frames(t);
      await t.enterText(find.byType(TextField).first, 'Rangkum teks jadi lima poin');
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await shot(t, 'res02_$suffix');
    });

    testWidgets('HIS/SET/ERR $suffix', (t) async {
      setPhoneSize(t);
      var fail = false;
      final api = ScriptedApi((r) {
        if (fail) throw const ApiException(ApiFailureKind.offline, 'OFFLINE', 'x');
        return r.initialInput.startsWith('Bantu') ? clarify(r) : result(r, prompt: prompt);
      });
      await t.pumpWidget(testApp(await testServices(api, prefs: prefs)));
      await frames(t);
      for (final text in ['Latihan SQL INNER JOIN dasar untuk kuis', 'Bantu aku memahami normalisasi basis data']) {
        await t.enterText(find.byType(TextField).first, text);
        await t.tap(find.text('Lanjut'));
        await frames(t, 20);
        await t.tap(find.byTooltip('Kembali'));
        await frames(t);
      }
      await t.tap(find.text('Riwayat'));
      await frames(t);
      await shot(t, 'his02_$suffix');
      await t.tap(find.byTooltip('Kembali'));
      await frames(t);
      await t.tap(find.byTooltip('Pengaturan'));
      await frames(t);
      await shot(t, 'set01_$suffix');
      await t.tap(find.byTooltip('Kembali'));
      await frames(t);
      fail = true;
      await t.enterText(find.byType(TextField).first, 'Ringkas materi');
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await shot(t, 'err01_$suffix');
    });
  }
}
