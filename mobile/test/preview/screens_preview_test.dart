@Tags(['preview'])
library;

// Render layar ke PNG untuk dibandingkan dengan Figma (bukan golden test regresi).
// Jalankan: flutter test test/preview --update-goldens   → hasil di build/previews/
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/core/config.dart';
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
      await frames(t);
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await t.tap(find.text('Latihan soal dan pembahasan'));
      FocusManager.instance.primaryFocus?.unfocus();
      await frames(t, 8);
      await shot(t, 'cl01_$suffix');
    });

    testWidgets('SYS-02 $suffix', (t) async {
      setPhoneSize(t);
      final gate = Completer<ComposeResponse>();
      final api = ScriptedApi((r) => r.turns.isEmpty ? clarify(r) : gate.future);
      await t.pumpWidget(testApp(await testServices(api, prefs: prefs)));
      await frames(t);
      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN buat kuis.');
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await t.tap(find.text('Buat sekarang'));
      await frames(t, 6);
      await shot(t, 'sys02_$suffix');
      gate.complete(result(api.requests.last, prompt: prompt));
      await frames(t, 6);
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

    testWidgets('REV-01/02 $suffix', (t) async {
      setPhoneSize(t);
      t.view.padding = const FakeViewPadding(top: 88, bottom: 44);
      final services = await testServices(ScriptedApi(result), prefs: prefs);
      const idea = 'Bantu aku belajar JOIN buat kuis.';
      final now = DateTime(2026, 12, 5);
      await services.sessions.save(Session(
        id: 'preview-revisi', initialInput: idea, purpose: Purpose.learning, depth: Depth.balanced,
        status: SessionStatus.completed, revision: 0, createdAt: now, updatedAt: now,
        generatedResult: const ComposeResult(prompt: prompt, readiness: Readiness.ready),
        turns: const [
          Turn(position: 1, questionId: 'q1', field: 'level', question: 'Sejauh mana kamu sudah mengenal SQL?',
              outcome: TurnOutcome.answered, answer: 'Pemula, baru paham SELECT dan WHERE.'),
          Turn(position: 2, questionId: 'q2', field: 'format', question: 'Kamu mau belajar lewat bentuk apa?',
              outcome: TurnOutcome.answered, answer: 'Latihan soal dan pembahasan',
              options: ['Penjelasan konsep dasar', 'Latihan soal dan pembahasan', 'Ringkasan poin cepat']),
          Turn(position: 3, questionId: 'q3', field: 'scope', question: 'Ada topik khusus yang mau dihindari?',
              outcome: TurnOutcome.skipped),
        ],
      ), allowCreate: true);
      await t.pumpWidget(testApp(services));
      await frames(t);
      await t.tap(find.text('Riwayat'));
      await frames(t);
      await t.tap(find.text(idea));
      await frames(t);
      await t.tap(find.byTooltip('Opsi sesi'));
      await frames(t);
      await t.tap(find.text('Perbaiki konteks'));
      await frames(t);
      await shot(t, 'rev01_$suffix');
      await t.tap(find.bySemanticsLabel('Ubah jawaban ke-2'));
      await frames(t);
      await t.tap(find.text('Penjelasan konsep dasar'));
      FocusManager.instance.primaryFocus?.unfocus();
      await frames(t);
      await shot(t, 'rev02_$suffix');
    });

    testWidgets('REP-01..04 $suffix', (t) async {
      setPhoneSize(t);
      t.view.padding = const FakeViewPadding(top: 88, bottom: 44);
      final api = ScriptedApi((r) => result(r, prompt: prompt))
        ..reportReply = () => throw const ApiException(ApiFailureKind.offline, 'OFFLINE', 'Koneksi terputus.');
      await t.pumpWidget(testApp(await testServices(api, prefs: prefs)));
      await frames(t);
      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN buat kuis.');
      await t.tap(find.text('Lanjut'));
      await frames(t, 20);
      await t.tap(find.byTooltip('Opsi sesi'));
      await frames(t);
      await t.tap(find.text('Laporkan hasil'));
      await frames(t);
      await t.tap(find.text('Tidak sesuai permintaan'));
      await frames(t);
      await shot(t, 'rep01_$suffix');
      await t.tap(find.text('Lanjut'));
      await frames(t);
      await shot(t, 'rep02_$suffix');
      await t.tap(find.text('Kirim laporan'));
      await frames(t);
      await shot(t, 'rep03_$suffix');
      api.reportReply = () => 'RPT-2026-8419';
      await t.tap(find.text('Coba lagi'));
      await frames(t);
      await shot(t, 'rep04_$suffix');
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

    testWidgets('DATA-01 & SET-04 $suffix', (t) async {
      setPhoneSize(t);
      t.view.padding = const FakeViewPadding(top: 88, bottom: 44);
      final launcher = FakeLinkLauncher(result: false);
      final services = await testServices(
        ScriptedApi(result),
        prefs: {if (dark) 'theme_mode': 'dark'},
        links: TamptLinks.fromConfig(
          privacyPolicyUrl: 'https://tampt.example.com/privasi',
          supportEmail: 'dukungan@tampt.example.com',
          release: true,
        ),
        linkLauncher: launcher,
      );
      await t.pumpWidget(testApp(services));
      await frames(t);
      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN buat kuis.');
      FocusManager.instance.primaryFocus?.unfocus();
      await frames(t);
      await t.tap(find.text('Lanjut'));
      await frames(t);
      await shot(t, 'data01_$suffix');
      await t.tap(find.text('Nanti saja'));
      await frames(t);
      await t.tap(find.byTooltip('Pengaturan'));
      await frames(t);
      await t.tap(find.text('Privasi & bantuan').last);
      await frames(t);
      await shot(t, 'set04_$suffix');
      await t.tap(find.text('Baca kebijakan privasi lengkap'));
      await frames(t);
      await shot(t, 'set04_fallback_$suffix');
    });

    testWidgets('ERR-02..05 & disabled $suffix', (t) async {
      setPhoneSize(t);
      t.view.padding = const FakeViewPadding(top: 88, bottom: 44);
      DateTime fixedClock() => DateTime(2026, 12, 5, 14, 28, 30);

      for (final (name, failure) in [
        (
          'err02',
          const ApiException(
            ApiFailureKind.quota,
            'RATE_LIMITED',
            'Batas pemakaian hari ini tercapai.',
            retryAfter: Duration(seconds: 90),
          ),
        ),
        (
          'err03',
          const ApiException(ApiFailureKind.blocked, 'CONTENT_BLOCKED', 'Permintaan ditolak.'),
        ),
        (
          'err04',
          const ApiException(ApiFailureKind.access, 'APP_CHECK_REQUIRED', 'Akses belum terverifikasi.'),
        ),
        (
          'err_disabled',
          const ApiException(ApiFailureKind.disabled, 'GENERATION_DISABLED', 'Penyusunan dihentikan.'),
        ),
      ]) {
        final services = await testServices(
          ScriptedApi((_) => throw failure),
          prefs: prefs,
          clock: fixedClock,
        );
        await t.pumpWidget(testApp(services));
        await frames(t);
        await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN buat kuis.');
        FocusManager.instance.primaryFocus?.unfocus();
        await t.tap(find.text('Lanjut'));
        await frames(t, 16);
        await shot(t, '${name}_$suffix');
        await t.pumpWidget(const SizedBox.shrink());
      }

      final pendingServices = await testServices(ScriptedApi(result), prefs: prefs, clock: fixedClock);
      final now = DateTime(2026, 12, 5, 14, 28);
      await pendingServices.sessions.save(
        Session(
          id: 'preview-err05',
          initialInput: 'Bantu aku belajar JOIN buat kuis.',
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
      await t.pumpWidget(testApp(pendingServices));
      await frames(t);
      await t.tap(find.text('Riwayat'));
      await frames(t);
      await t.tap(find.text('Bantu aku belajar JOIN buat kuis.'));
      await frames(t);
      await shot(t, 'err05_$suffix');
    });
  }
}
