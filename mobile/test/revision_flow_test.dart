import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/app_services.dart';
import 'package:tampt/core/widgets/controls.dart';
import 'package:tampt/data/models.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';

const _idea = 'Latihan graf untuk kuis';
const _turns = [
  Turn(
    position: 1,
    questionId: 'q1',
    field: 'format',
    question: 'Mau belajar dengan cara apa?',
    options: ['Ringkasan', 'Latihan'],
    outcome: TurnOutcome.answered,
    answer: 'Ringkasan — pakai graf kecil',
  ),
  Turn(
    position: 2,
    questionId: 'q2',
    field: 'level',
    question: 'Sejauh mana kamu memahami graf?',
    options: ['Pemula', 'Lanjutan'],
    outcome: TurnOutcome.skipped,
  ),
  Turn(
    position: 3,
    questionId: 'q3',
    field: 'topic',
    question: 'Topik mana yang ingin dibahas?',
    outcome: TurnOutcome.answered,
    answer: 'Pohon',
  ),
];

Session _session({bool completed = false, List<Turn> turns = _turns}) =>
    Session(
      id: 'sesi-revisi-uji',
      initialInput: _idea,
      purpose: Purpose.learning,
      purposeResolved: ResolvedPurpose.learning,
      depth: Depth.deep,
      status: completed ? SessionStatus.completed : SessionStatus.clarifying,
      revision: 0,
      createdAt: DateTime(2026, 12, 5),
      updatedAt: DateTime(2026, 12, 5),
      turns: turns,
      pendingQuestion: completed
          ? null
          : const Question(
              id: 'q4',
              field: 'quantity',
              text: 'Berapa banyak soal?',
            ),
      draftAnswer: completed ? null : 'Draf pertanyaan aktif',
      generatedResult: completed
          ? const ComposeResult(
              prompt: 'Hasil asli.',
              readiness: Readiness.ready,
            )
          : null,
      editedPrompt: completed ? 'Hasil yang diedit.' : null,
    );

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await _frames(tester);
}

Future<void> _openHistory(WidgetTester tester, AppServices services) async {
  await tester.pumpWidget(testApp(services));
  await _frames(tester);
  await _tap(tester, find.text('Riwayat'));
  await _tap(tester, find.text(_idea));
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets(
    'revisi dari klarifikasi mengubah jawaban terlewati dan melanjutkan cabang baru',
    (tester) async {
      setPhoneSize(tester);
      final api = ScriptedApi(question);
      final services = await testServices(api, prefs: {'notice_version': 1});
      await services.sessions.save(_session(), allowCreate: true);
      await _openHistory(tester, services);
      await _tap(tester, find.byTooltip('Opsi sesi'));
      await _tap(tester, find.text('Tinjau jawabanmu'));
      expect(find.text('Dilewati'), findsOneWidget);
      await _tap(tester, find.bySemanticsLabel('Ubah jawaban ke-2'));
      expect(
        find.text('Pertanyaan setelah ini dan hasilnya akan disusun ulang.'),
        findsOneWidget,
      );
      expect(
        find.text('Hasil yang sudah kamu edit akan diganti.'),
        findsNothing,
      );

      await _tap(tester, find.text('Pemula'));
      final note = '${'x' * 590}😀';
      final input = find.byType(TextField);
      await tester.ensureVisible(input);
      await tester.enterText(input, '${note}x');
      await _frames(tester);
      final save = find.widgetWithText(PrimaryButton, 'Simpan perubahan');
      expect(tester.widget<PrimaryButton>(save).onPressed, isNull);
      expect(find.text('592/591'), findsOneWidget);
      await tester.enterText(input, ' $note ');
      await _frames(tester);
      await _tap(tester, save);

      expect(find.text('Draf tersimpan'), findsOneWidget);
      expect(api.requests, isEmpty);
      final saved = (await services.sessions.list()).single;
      expect(saved.revision, 1);
      expect(saved.pendingQuestion, isNull);
      expect(saved.draftAnswer, isNull);
      expect(saved.turns.map((turn) => turn.questionId), ['q1', 'q2']);
      expect(saved.turns.first.answer, _turns.first.answer);
      expect(saved.turns.last.outcome, TurnOutcome.answered);
      expect(saved.turns.last.answer, 'Pemula — $note');

      await tester.pumpWidget(const SizedBox.shrink());
      await _openHistory(tester, services);
      expect(find.text('Draf tersimpan'), findsOneWidget);
      expect(api.requests, isEmpty);
      await _tap(tester, find.text('Lanjut'));
      expect(api.requests.single.turns.map((turn) => turn.answer), [
        _turns.first.answer,
        'Pemula — $note',
      ]);
    },
  );

  testWidgets(
    'revisi dari hasil memperingatkan dampak dan bisa dibatalkan sebelum disimpan',
    (tester) async {
      setPhoneSize(tester);
      final api = ScriptedApi(result);
      final services = await testServices(api);
      await services.sessions.save(
        _session(completed: true),
        allowCreate: true,
      );
      await _openHistory(tester, services);
      await _tap(tester, find.byTooltip('Opsi sesi'));
      await _tap(tester, find.text('Perbaiki konteks'));
      await _tap(tester, find.bySemanticsLabel('Ubah jawaban ke-1'));
      expect(
        find.text('Hasil yang sudah kamu edit akan diganti.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'pakai graf kecil',
      );
      await _tap(tester, find.text('Latihan'));
      await _tap(tester, find.text('Batal'));
      expect(find.text('Tinjau jawabanmu'), findsOneWidget);
      var saved = (await services.sessions.list()).single;
      expect(saved.revision, 0);
      expect(saved.turns.first.answer, _turns.first.answer);
      expect(saved.currentPrompt, 'Hasil yang diedit.');

      await _tap(tester, find.bySemanticsLabel('Ubah jawaban ke-1'));
      await _tap(tester, find.text('Latihan'));
      await _tap(tester, find.text('Simpan perubahan'));
      expect(find.text('Draf tersimpan'), findsOneWidget);
      saved = (await services.sessions.list()).single;
      expect(saved.revision, 1);
      expect(saved.generatedResult, isNull);
      expect(saved.editedPrompt, isNull);
      expect(saved.turns.single.answer, 'Latihan — pakai graf kecil');
      expect(api.requests, isEmpty);
    },
  );

  testWidgets(
    'hasil tanpa jawaban masih bisa membuka revisi ide dari tinjauan',
    (tester) async {
      setPhoneSize(tester);
      final services = await testServices(ScriptedApi(result));
      await services.sessions.save(
        _session(completed: true, turns: []),
        allowCreate: true,
      );
      await _openHistory(tester, services);
      await _tap(tester, find.byTooltip('Opsi sesi'));
      await _tap(tester, find.text('Perbaiki konteks'));
      expect(find.text('Belum ada jawaban klarifikasi.'), findsOneWidget);
      await _tap(tester, find.bySemanticsLabel('Ubah ide atau tujuan'));
      expect(find.text('Ubah ide atau tujuan'), findsOneWidget);
    },
  );
}
