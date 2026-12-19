import 'dart:async';
import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/core/theme/tampt_theme.dart';
import 'package:tampt/core/widgets/controls.dart';
import 'package:tampt/core/widgets/titik_susun.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';

Future<void> _pumpFrames(WidgetTester t, [int count = 10]) async {
  for (var i = 0; i < count; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

TitikSusunPainter _findTitikPainter(WidgetTester t, {TitikState? state}) {
  for (final widget in t.widgetList<CustomPaint>(find.byType(CustomPaint))) {
    final painter = widget.painter;
    if (painter is TitikSusunPainter && (state == null || painter.state == state)) {
      return painter;
    }
  }
  fail('TitikSusunPainter${state == null ? '' : ' ($state)'} tidak ditemukan.');
}

Future<void> _sendLifecycle(WidgetTester t, String state) =>
    t.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.lifecycle.name,
      const StringCodec().encodeMessage('AppLifecycleState.$state'),
      null,
    );

void _expectTouchTarget(WidgetTester t, Finder finder, {String? reason}) {
  final size = t.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48.0), reason: '${reason ?? finder} width=${size.width}');
  expect(size.height, greaterThanOrEqualTo(48.0), reason: '${reason ?? finder} height=${size.height}');
}

void main() {
  setUpAll(loadAppFonts);

  group('MOT-05: mendarat 560 ms, Salin aktif frame 1, reduced motion, dan stop di latar', () {
    testWidgets('MOT-05 berjalan 560 ms dan Salin prompt aktif sejak frame pertama', (t) async {
      setPhoneSize(t);
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      final gate = Completer<ComposeResponse>();
      final api = ScriptedApi((r) => gate.future);
      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await _pumpFrames(t, 4);
      await t.enterText(find.byType(TextField).first, 'Susun latihan SQL INNER JOIN lengkap.');
      await t.tap(find.text('Lanjut'));
      await _pumpFrames(t, 6); // Tunggu perpindahan Beranda ke sesi, sementara API masih tertunda.
      expect(api.requests, hasLength(1));

      gate.complete(result(api.requests.single, prompt: 'Prompt siap salin pada frame pertama.'));
      await t.pump(); // Bangun ResultView pada frame pertama (t = 0 ms).

      final painter = _findTitikPainter(t, state: TitikState.tidy);
      expect(painter.reduceMotion, isFalse);
      expect(painter.progress.value, lessThan(1.0));

      // Tombol Salin aktif sejak frame pertama tanpa menunggu 560 ms selesai.
      final copyButton = find.widgetWithText(PrimaryButton, 'Salin prompt');
      expect(t.widget<PrimaryButton>(copyButton).onPressed, isNotNull);
      final copySemantics = find.bySemanticsLabel('Salin prompt');
      expect(copySemantics, findsOneWidget);
      expect(t.getSemantics(copySemantics).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      await t.tap(copyButton);
      await t.pump();
      expect(copied, 'Prompt siap salin pada frame pertama.');
      expect(find.text('Prompt disalin'), findsOneWidget);

      // Di tengah durasi 560 ms masih bergerak; setelah 560 ms mendarat di 1.0.
      await t.pump(const Duration(milliseconds: 280));
      expect(_findTitikPainter(t, state: TitikState.tidy).progress.value, inExclusiveRange(0.0, 1.0));
      await t.pump(const Duration(milliseconds: 300));
      expect(_findTitikPainter(t, state: TitikState.tidy).progress.value, 1.0);
    });

    testWidgets('reduced motion langsung menampilkan keadaan akhir MOT-05 pada frame pertama', (t) async {
      setPhoneSize(t);
      t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

      await t.pumpWidget(
        MaterialApp(
          theme: buildTamptTheme(Brightness.light),
          home: const Scaffold(
            body: SizedBox(
              width: 300,
              height: 40,
              child: TitikSusun(state: TitikState.tidy, seed: 88, animateLanding: true),
            ),
          ),
        ),
      );

      final painter = _findTitikPainter(t, state: TitikState.tidy);
      expect(painter.reduceMotion, isTrue);
      expect(painter.progress.value, 1.0);
    });

    testWidgets('AnimationController TitikSusun berhenti saat AppLifecycleState.paused dan lanjut saat resumed',
        (t) async {
      setPhoneSize(t);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTamptTheme(Brightness.light),
          home: const Scaffold(
            body: SizedBox(
              width: 300,
              height: 120,
              child: TitikSusun(state: TitikState.composing, seed: 42),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 120));
      final beforePause = _findTitikPainter(t, state: TitikState.composing).progress.value;
      expect(beforePause, greaterThan(0.0));

      await _sendLifecycle(t, 'paused');
      try {
        await t.pump();
        final frozen = _findTitikPainter(t, state: TitikState.composing).progress.value;
        await t.pump(const Duration(milliseconds: 400));
        expect(_findTitikPainter(t, state: TitikState.composing).progress.value, frozen);

        await _sendLifecycle(t, 'resumed');
        await t.pump();
        await t.pump(const Duration(milliseconds: 240));
        expect(_findTitikPainter(t, state: TitikState.composing).progress.value, isNot(frozen));
      } finally {
        await _sendLifecycle(t, 'resumed');
      }
    });

    testWidgets('TitikState.tidy tidak menjadwalkan frame berulang setelah pendaratan 560 ms', (t) async {
      setPhoneSize(t);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTamptTheme(Brightness.light),
          home: const Scaffold(
            body: SizedBox(
              width: 300,
              height: 76,
              child: TitikSusun(state: TitikState.tidy, seed: 88, animateLanding: true),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 900));
      expect(_findTitikPainter(t, state: TitikState.tidy).progress.value, 1.0);
      expect(t.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('morph TitikSusun berlanjut sampai 1.0 setelah AppLifecycleState.paused dan resumed', (t) async {
      setPhoneSize(t);
      Widget buildWithState(TitikState s) => MaterialApp(
            theme: buildTamptTheme(Brightness.light),
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 120,
                child: TitikSusun(state: s, seed: 8),
              ),
            ),
          );

      await t.pumpWidget(buildWithState(TitikState.cloud));
      await t.pump(const Duration(milliseconds: 40));
      await t.pumpWidget(buildWithState(TitikState.composing));
      await t.pump(const Duration(milliseconds: 160));
      final pausedVal = _findTitikPainter(t, state: TitikState.composing).morphProgress!.value;
      expect(pausedVal, inExclusiveRange(0.0, 1.0));

      await _sendLifecycle(t, 'paused');
      try {
        await t.pump();
        await t.pump(const Duration(milliseconds: 900));
        expect(_findTitikPainter(t, state: TitikState.composing).morphProgress!.value, pausedVal);

        await _sendLifecycle(t, 'resumed');
        await t.pump();
        await t.pump(const Duration(milliseconds: 700));
        expect(_findTitikPainter(t, state: TitikState.composing).morphProgress!.value, 1.0);
      } finally {
        await _sendLifecycle(t, 'resumed');
      }
    });
  });

  group('Aksesibilitas: label, selected, pengumuman satu kali, target sentuh ≥48 dp, dan urutan fokus', () {
    testWidgets('pengumuman satu kali dikirim untuk pertanyaan baru, salin berhasil, dan laporan terkirim', (t) async {
      setPhoneSize(t);
      final announcements = <String>[];
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
        SystemChannels.accessibility,
        (message) async {
          if (message is Map && message['type'] == 'announce') {
            final data = message['data'] as Map;
            announcements.add(data['message'] as String);
          }
          return null;
        },
      );
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          ));
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);

      final api = ScriptedApi(
        (r) => r.turns.isEmpty
            ? question(r, options: const ['Penjelasan konsep dasar', 'Latihan soal'])
            : result(r, prompt: 'Prompt hasil untuk pengumuman.'),
      )..reportReply = () => 'RPT-2026-8419';

      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await _pumpFrames(t, 4);
      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN');
      await t.tap(find.text('Lanjut'));
      await _pumpFrames(t, 14);

      expect(announcements.where((m) => m.contains('Pertanyaan 1, hingga 3')), hasLength(1));

      // Berinteraksi pada pertanyaan yang sama tidak mengulang pengumuman pertanyaan.
      await t.tap(find.text('Penjelasan konsep dasar'));
      await _pumpFrames(t, 4);
      expect(announcements.where((m) => m.contains('Pertanyaan 1, hingga 3')), hasLength(1));

      await t.tap(find.text('Lanjut'));
      await _pumpFrames(t, 14);
      await t.tap(find.text('Salin prompt'));
      await _pumpFrames(t, 4);
      expect(announcements.where((m) => m == 'Prompt disalin'), hasLength(1));

      await t.tap(find.byTooltip('Opsi sesi'));
      await _pumpFrames(t, 4);
      await t.tap(find.text('Laporkan hasil'));
      await _pumpFrames(t, 4);
      await t.tap(find.text('Tidak sesuai permintaan'));
      await _pumpFrames(t, 4);
      await t.tap(find.text('Lanjut'));
      await _pumpFrames(t, 4);
      await t.tap(find.text('Kirim laporan'));
      await _pumpFrames(t, 4);
      expect(
        announcements.where((m) => m == 'Laporan terkirim. Nomor referensi RPT-2026-8419.'),
        hasLength(1),
      );
    });

    testWidgets('HOM-01, CL-01, dan RES-02 memenuhi target sentuh ≥48 dp, label, selected, dan urutan fokus visual',
        (t) async {
      setPhoneSize(t);
      final semantics = t.ensureSemantics();
      try {

      final api = ScriptedApi((r) {
        if (r.turns.isEmpty) {
          return question(r, options: const ['Penjelasan konsep dasar', 'Latihan soal']);
        }
        return result(
          r,
          prompt: 'Ringkas teks sumber.\n\nTeks sumber\n[[TEKS_SUMBER]]',
          unresolved: const [Unresolved(field: 'source_text', label: 'Teks sumber', placeholder: '[[TEKS_SUMBER]]')],
        );
      });
      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await _pumpFrames(t, 6);

      // HOM-01: target sentuh ≥48 dp dan urutan visual atas → bawah.
      final riwayat = find.bySemanticsLabel('Riwayat');
      final pengaturan = find.bySemanticsLabel('Pengaturan');
      final composer = find.byType(TextField).first;
      final tujuan = find.bySemanticsLabel('Tujuan: Otomatis. Ubah tujuan');
      final kedalaman = find.bySemanticsLabel('Kedalaman: Seimbang. Ubah kedalaman');
      final contoh = find.ancestor(of: find.text('Latihan JOIN untuk kuis'), matching: find.byType(InkWell)).first;
      final lanjutHome = find.widgetWithText(PrimaryButton, 'Lanjut');

      for (final f in [riwayat, pengaturan, tujuan, kedalaman, contoh, lanjutHome]) {
        _expectTouchTarget(t, f);
      }
      for (final f in [riwayat, pengaturan, tujuan, kedalaman, lanjutHome]) {
        expect(t.getSemantics(f).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      }
      expect(t.getTopLeft(riwayat).dy, lessThan(t.getTopLeft(composer).dy));
      expect(t.getTopLeft(composer).dy, lessThan(t.getTopLeft(tujuan).dy));
      expect(t.getTopLeft(tujuan).dy, lessThan(t.getTopLeft(contoh).dy));
      expect(t.getTopLeft(contoh).dy, lessThan(t.getTopLeft(lanjutHome).dy));

      // CL-01: target sentuh ≥48 dp, selected pada ChoiceSlab, label progres, dan urutan visual.
      await t.enterText(composer, 'Ringkas teks basis data');
      await t.tap(lanjutHome);
      await _pumpFrames(t, 14);

      expect(find.bySemanticsLabel('Pertanyaan 1, hingga 3'), findsOneWidget);
      final kembaliCl = find.bySemanticsLabel('Kembali');
      final opsiSesiCl = find.bySemanticsLabel('Opsi sesi');
      final buatSekarang = find.bySemanticsLabel('Buat sekarang');
      final ubahIde = find.bySemanticsLabel('Ubah idemu');
      expect(ubahIde, findsOneWidget);
      final slab = find.ancestor(of: find.text('Penjelasan konsep dasar'), matching: find.byType(ChoiceSlab));
      final lewati = find.widgetWithText(SubtleTextButton, 'Lewati');
      final lanjutCl = find.widgetWithText(PrimaryButton, 'Lanjut');

      for (final f in [kembaliCl, opsiSesiCl, buatSekarang, ubahIde, slab, lewati, lanjutCl]) {
        _expectTouchTarget(t, f);
      }
      for (final f in [kembaliCl, opsiSesiCl, buatSekarang, ubahIde]) {
        expect(t.getSemantics(f).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      }
      expect(t.getSemantics(slab).flagsCollection.isSelected, isNot(Tristate.isTrue));
      await t.tap(slab);
      await _pumpFrames(t, 4);
      expect(t.getSemantics(slab).flagsCollection.isSelected, Tristate.isTrue);

      expect(t.getTopLeft(kembaliCl).dy, lessThan(t.getTopLeft(buatSekarang).dy));
      expect(t.getTopLeft(buatSekarang).dy, lessThan(t.getTopLeft(ubahIde).dy));
      expect(t.getTopLeft(ubahIde).dy, lessThan(t.getTopLeft(slab).dy));
      expect(t.getTopLeft(slab).dy, lessThan(t.getTopLeft(lanjutCl).dy));

      // RES-02: target sentuh ≥48 dp, label "Bagikan prompt", dan urutan visual.
      await t.tap(lanjutCl);
      await _pumpFrames(t, 14);

      final kembaliRes = find.bySemanticsLabel('Kembali');
      final opsiSesiRes = find.bySemanticsLabel('Opsi sesi');
      final chipIsian = find.ancestor(of: find.text('TEKS_SUMBER'), matching: find.byType(InkWell)).first;
      final refinement = find.ancestor(of: find.text('1 hal yang diperjelas'), matching: find.byType(InkWell)).first;
      final editButton = find.ancestor(of: find.text('Edit'), matching: find.byType(InkWell)).first;
      final salin = find.widgetWithText(PrimaryButton, 'Salin prompt');
      final bagikan = find.bySemanticsLabel('Bagikan prompt');

      for (final f in [kembaliRes, opsiSesiRes, chipIsian, refinement, editButton, salin, bagikan]) {
        _expectTouchTarget(t, f);
      }
      for (final f in [kembaliRes, opsiSesiRes, salin, bagikan]) {
        expect(t.getSemantics(f).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      }
      expect(t.getTopLeft(kembaliRes).dy, lessThan(t.getTopLeft(chipIsian).dy));
      expect(t.getTopLeft(chipIsian).dy, lessThan(t.getTopLeft(refinement).dy));
      expect(t.getTopLeft(refinement).dy, lessThan(t.getTopLeft(editButton).dy));
      expect(t.getTopLeft(editButton).dy, lessThan(t.getTopLeft(salin).dy));
      } finally {
        semantics.dispose();
      }
    });
  });

  group('Responsivitas: 360×800, 412×915, keyboard di layar pendek, dan skala teks 1,3× serta 2,0×', () {
    for (final (label, size, scale) in const [
      ('360×800 1.0×', Size(360, 800), 1.0),
      ('412×915 1.0×', Size(412, 915), 1.0),
      ('360×800 1.3×', Size(360, 800), 1.3),
      ('360×800 2.0×', Size(360, 800), 2.0),
    ]) {
      testWidgets('tujuh layar inti bebas overflow pada $label', (t) async {
        setPhoneSize(t, width: size.width, height: size.height);
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

        final gate = Completer<ComposeResponse>();
        var call = 0;
        final api = ScriptedApi((r) {
          call++;
          if (call == 1) return question(r, options: const ['Penjelasan konsep dasar', 'Latihan soal']);
          if (call == 2) return gate.future;
          return result(
            r,
            prompt: 'Ringkas teks sumber.\n\nTeks sumber\n[[TEKS_SUMBER]]',
            unresolved: const [Unresolved(field: 'source_text', label: 'Teks sumber', placeholder: '[[TEKS_SUMBER]]')],
          );
        });
        final services = await testServices(api, prefs: {'notice_version': 1});
        final now = DateTime(2026, 12, 5, 10, 0);
        await services.sessions.save(
          Session(
            id: 'riwayat-1',
            initialInput: 'Latihan SQL INNER JOIN dasar untuk kuis',
            purpose: Purpose.learning,
            purposeResolved: ResolvedPurpose.learning,
            depth: Depth.balanced,
            status: SessionStatus.completed,
            revision: 0,
            createdAt: now,
            updatedAt: now,
            generatedResult: const ComposeResult(prompt: 'Prompt siap dipakai.', readiness: Readiness.ready),
          ),
          allowCreate: true,
        );
        await services.sessions.save(
          Session(
            id: 'riwayat-2',
            initialInput: 'Bantu aku memahami normalisasi basis data',
            purpose: Purpose.learning,
            purposeResolved: ResolvedPurpose.learning,
            depth: Depth.balanced,
            status: SessionStatus.clarifying,
            revision: 0,
            createdAt: now,
            updatedAt: now.add(const Duration(minutes: 1)),
            pendingQuestion: const Question(id: 'q1', field: 'format', text: 'Mau belajar lewat bentuk apa?'),
          ),
          allowCreate: true,
        );

        await t.pumpWidget(testApp(services));
        await _pumpFrames(t, 4);
        expect(t.takeException(), isNull, reason: 'HOM-01 $label');

        // HIS-02
        await t.tap(find.bySemanticsLabel('Riwayat'));
        await _pumpFrames(t, 4);
        expect(t.takeException(), isNull, reason: 'HIS-02 $label');

        // RES-01 (dari Riwayat)
        await t.tap(find.text('Latihan SQL INNER JOIN dasar untuk kuis'));
        await _pumpFrames(t, 8);
        expect(t.takeException(), isNull, reason: 'RES-01 $label');
        final resultMeta = find.text('Belajar · Seimbang · tanpa pertanyaan');
        expect(t.renderObject<RenderParagraph>(resultMeta).didExceedMaxLines, isFalse, reason: 'Metadata RES-01 $label');
        await t.tap(find.byTooltip('Kembali').last);
        await _pumpFrames(t, 6);
        await t.tap(find.byTooltip('Kembali').last);
        await _pumpFrames(t, 6);

        // SET-01
        await t.tap(find.bySemanticsLabel('Pengaturan'));
        await _pumpFrames(t, 6);
        expect(t.takeException(), isNull, reason: 'SET-01 $label');
        await t.tap(find.byTooltip('Kembali').last);
        await _pumpFrames(t, 6);

        // CL-01 -> SYS-02 -> RES-02
        await t.enterText(find.byType(TextField).first, 'Ringkas teks basis data');
        await t.tap(find.widgetWithText(PrimaryButton, 'Lanjut'));
        await _pumpFrames(t, 12);
        expect(t.takeException(), isNull, reason: 'CL-01 $label');
        for (final text in ['Pertanyaan 1 · hingga 3', 'Buat sekarang']) {
          expect(
            t.renderObject<RenderParagraph>(find.text(text)).didExceedMaxLines,
            isFalse,
            reason: 'CL-01 $label · $text',
          );
        }

        await t.tap(find.bySemanticsLabel('Buat sekarang'));
        await _pumpFrames(t, 6);
        expect(find.text('Menyusun prompt'), findsOneWidget);
        expect(t.takeException(), isNull, reason: 'SYS-02 $label');

        gate.complete(result(
          api.requests.last,
          prompt: 'Ringkas teks sumber.\n\nTeks sumber\n[[TEKS_SUMBER]]',
          unresolved: const [Unresolved(field: 'source_text', label: 'Teks sumber', placeholder: '[[TEKS_SUMBER]]')],
        ));
        await _pumpFrames(t, 10);
        expect(t.takeException(), isNull, reason: 'RES-02 $label');
        final resultStatus = find.text('Perlu dilengkapi');
        expect(t.renderObject<RenderParagraph>(resultStatus).didExceedMaxLines, isFalse, reason: 'Status RES-02 $label');
      });
    }

    testWidgets('layar pendek 360×640 dengan keyboard terbuka bebas overflow di HOM-02, CL-01, dan RES-03', (t) async {
      setPhoneSize(t, width: 360, height: 640);
      t.view.viewInsets = const FakeViewPadding(bottom: 520); // 260 dp pada dpr=2
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

      final api = ScriptedApi((r) => r.turns.isEmpty
          ? question(r, options: const ['Penjelasan konsep dasar', 'Latihan soal'])
          : result(r, prompt: 'Tujuan\nSiapkan latihan SQL dasar.'));
      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await _pumpFrames(t, 6);
      expect(t.takeException(), isNull, reason: 'HOM-02 keyboard');

      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN');
      await t.tap(find.widgetWithText(PrimaryButton, 'Lanjut'));
      await _pumpFrames(t, 12);
      expect(t.takeException(), isNull, reason: 'CL-01 keyboard');

      await t.ensureVisible(find.text('Penjelasan konsep dasar'));
      await t.pump();
      await t.tap(find.text('Penjelasan konsep dasar'));
      await _pumpFrames(t, 4);
      await t.tap(find.widgetWithText(PrimaryButton, 'Lanjut'));
      await _pumpFrames(t, 12);
      await t.tap(find.text('Edit'));
      await _pumpFrames(t, 6);
      expect(t.takeException(), isNull, reason: 'RES-03 keyboard');
    });

    testWidgets('regresi F-21: 360×640 dengan status bar + Gboard 310 dp menyusutkan header CL-01/RES-03 tanpa overflow',
        (t) async {
      setPhoneSize(t, width: 360, height: 640);
      t.view.padding = const FakeViewPadding(top: 56); // 28 dp status bar (dpr=2)
      t.view.viewPadding = const FakeViewPadding(top: 56);
      t.view.viewInsets = const FakeViewPadding(bottom: 620); // 310 dp Gboard + toolbar (dpr=2)
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);
      addTearDown(t.view.resetViewInsets);

      final api = ScriptedApi((r) => r.turns.isEmpty
          ? question(r, options: const ['Penjelasan konsep dasar', 'Latihan soal'])
          : result(r, prompt: 'Tujuan\nSiapkan latihan SQL dasar.'));
      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await _pumpFrames(t, 6);
      expect(t.takeException(), isNull, reason: 'HOM-02 310 dp IME');

      await t.enterText(find.byType(TextField).first, 'Bantu aku belajar JOIN');
      await t.tap(find.widgetWithText(PrimaryButton, 'Lanjut'));
      await _pumpFrames(t, 12);
      expect(t.takeException(), isNull, reason: 'CL-01 310 dp IME');
      expect(find.byType(ProgressCapsules), findsNothing, reason: 'SessionBand CL-01 harus ringkas saat IME terbuka');

      await t.ensureVisible(find.text('Penjelasan konsep dasar'));
      await t.pump();
      await t.tap(find.text('Penjelasan konsep dasar'));
      await _pumpFrames(t, 4);
      await t.tap(find.widgetWithText(PrimaryButton, 'Lanjut'));
      await _pumpFrames(t, 12);
      await t.tap(find.text('Edit'));
      await _pumpFrames(t, 6);
      expect(t.takeException(), isNull, reason: 'RES-03 310 dp IME bebas overflow');
      expect(find.byType(TitikSusun), findsNothing, reason: 'SessionBand RES-03 harus ringkas saat IME terbuka');
      expect(find.text('1 hal yang diperjelas'), findsNothing, reason: 'RefinementRow disembunyikan saat IME terbuka');

      final selesaiRect = t.getRect(find.text('Selesai'));
      final salinRect = t.getRect(find.widgetWithText(PrimaryButton, 'Salin prompt'));
      expect(selesaiRect.overlaps(salinRect), isFalse, reason: 'Tombol Selesai tidak boleh bertumpuk dengan Salin');
    });

    testWidgets('RES-02 pada 360×800 skala 2.0× dengan padding sistem menjaga tinggi prompt terbaca tanpa overflow',
        (t) async {
      setPhoneSize(t, width: 360, height: 800);
      t.view.padding = const FakeViewPadding(top: 56, bottom: 48); // 28 dp status bar + 24 dp nav bar (dpr=2)
      t.view.viewPadding = const FakeViewPadding(top: 56, bottom: 48);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

      final api = ScriptedApi((r) => result(
            r,
            prompt: 'Ringkas teks sumber.\n\n[[TEKS_SUMBER]]',
            unresolved: const [
              Unresolved(
                field: 'source_text',
                label: 'Teks sumber',
                placeholder: '[[TEKS_SUMBER]]',
              ),
            ],
          ));
      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await _pumpFrames(t, 6);
      await t.enterText(find.byType(TextField).first, 'Ringkas teks berikut');
      await t.tap(find.widgetWithText(PrimaryButton, 'Lanjut'));
      await _pumpFrames(t, 12);

      expect(t.takeException(), isNull, reason: 'RES-02 pada 360×800 2.0× harus bebas overflow');
      final fieldBox = t.renderObject<RenderBox>(find.byType(TextField).first);
      expect(fieldBox.size.height, greaterThanOrEqualTo(40.0), reason: 'Area teks prompt harus tetap terbaca');
      expect(find.widgetWithText(PrimaryButton, 'Salin prompt'), findsOneWidget);
    });
  });
}
