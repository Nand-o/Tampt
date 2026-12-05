import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/app_services.dart';
import 'package:tampt/core/widgets/controls.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';

const _question = '  Bentuk latihan apa? 😀\r\nKuis atau esai?  ';
const _prompt = '  Buat tiga soal. 😀\r\n\n[[TOPIK]]  ';
const _edit = 'Teks pribadi yang ditambahkan di editor.';
const _ref = 'cab01234-9876-4abc-9123-0123456789ab';
const _receipt = 'RPT-2026-8419';
const _offline = ApiException(ApiFailureKind.offline, 'OFFLINE', 'Tidak ada koneksi.');

Session _session(bool question, String? ref) {
  final now = DateTime(2026, 12, 5);
  return Session(
    id: 'sesi-laporan',
    initialInput: 'Latihan graf sintetis',
    purpose: Purpose.learning,
    depth: Depth.balanced,
    createdAt: now,
    updatedAt: now,
    revision: 0,
    status: question ? SessionStatus.clarifying : SessionStatus.completed,
    pendingQuestion: question ? Question(id: 'q1', field: 'format', text: _question, outputRef: ref) : null,
    draftAnswer: question ? 'Draf jawaban' : null,
    generatedResult: question ? null : ComposeResult(prompt: _prompt, readiness: Readiness.ready, outputRef: ref),
    editedPrompt: question ? null : _edit,
  );
}

Future<void> _pump(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.tap(finder);
  await _pump(t);
}

Finder _inSheet(String label) => find.descendant(of: find.byType(BottomSheet), matching: find.text(label));

Future<void> _open(WidgetTester t, AppServices services, {bool question = false, String? ref = _ref}) async {
  setPhoneSize(t);
  final session = _session(question, ref);
  await services.sessions.save(session, allowCreate: true);
  await t.pumpWidget(testApp(services));
  await _pump(t);
  await _tap(t, find.text('Riwayat'));
  await _tap(t, find.text(session.initialInput));
  await _menu(t, question);
}

Future<void> _menu(WidgetTester t, bool question) async {
  await _tap(t, find.byTooltip('Opsi sesi'));
  await _tap(t, find.text(question ? 'Laporkan pertanyaan ini' : 'Laporkan hasil'));
}

Future<void> _choose(WidgetTester t, ReportReason reason) async {
  await _tap(t, _inSheet(reason.label));
  await _tap(t, _inSheet('Lanjut'));
}

class _FailFirstReference extends MemorySessionStore {
  bool fail = true;
  @override
  Future<void> patch(String id, Map<String, Object?> values) async {
    if (values.containsKey('last_report_id') && fail) {
      fail = false;
      throw StateError('Penyimpanan uji penuh');
    }
    await super.patch(id, values);
  }
}

void main() {
  setUpAll(loadAppFonts);
  for (final question in [true, false]) {
    final kind = question ? 'question' : 'result';
    for (final include in [true, false]) {
      testWidgets('WF-T09 · $kind dengan cuplikan $include', (t) async {
        final api = ScriptedApi(untilLimit)..reportReply = () => _receipt;
        final services = await testServices(api);
        await _open(t, services, question: question);
        for (final reason in ReportReason.values) {
          expect(_inSheet(reason.label), findsOneWidget);
        }
        final reason = question ? ReportReason.personalInfo : ReportReason.inaccurate;
        await _choose(t, reason);
        expect(_inSheet(question ? 'Pertanyaan' : 'Hasil prompt'), findsOneWidget);
        expect(_inSheet(_ref), findsOneWidget);
        expect(_inSheet(reason.label), findsOneWidget);
        expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
        final original = question ? _question : _prompt;
        expect(_inSheet(original), findsNothing);
        String? preview;
        if (include) {
          await _tap(t, _inSheet('Sertakan cuplikan teks'));
          preview = t.widget<Text>(_inSheet(original)).data;
          expect(preview, original);
        }
        expect(_inSheet(_edit), findsNothing);
        expect(api.reports, isEmpty);
        await _tap(t, _inSheet('Kirim laporan'));
        final sent = api.reports.single;
        expect(
          sent['clientReportId'],
          matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
        );
        expect(sent['kind'], kind);
        expect(sent['outputRef'], _ref);
        expect(sent['excerpt'], preview);
        expect(sent['reason'], reason);
        expect(_inSheet('Laporan terkirim. Nomor referensi $_receipt.'), findsOneWidget);
        await _tap(t, _inSheet('Kembali'));
        final stored = (await services.sessions.get('sesi-laporan'))!;
        expect(stored.lastReportId, _receipt);
        expect(question ? stored.draftAnswer : stored.editedPrompt, question ? 'Draf jawaban' : _edit);
      });
    }
    testWidgets('WF-T09 · $kind lama tanpa referensi memberi penjelasan', (t) async {
      final api = ScriptedApi(untilLimit);
      await _open(t, await testServices(api), question: question, ref: null);
      expect(find.textContaining('belum memiliki referensi'), findsOneWidget);
      expect(_inSheet('Lanjut'), findsNothing);
      await _tap(t, _inSheet('Kembali'));
      expect(api.reports, isEmpty);
    });
  }

  testWidgets('WF-T09 · kembali mempertahankan isian dan Batal menutup tanpa mengirim', (t) async {
    final api = ScriptedApi(untilLimit);
    final services = await testServices(api);
    await _open(t, services);
    await _choose(t, ReportReason.other);
    await _tap(t, _inSheet('Sertakan cuplikan teks'));
    await _tap(t, _inSheet('Kembali'));
    await _tap(t, _inSheet('Lanjut'));
    expect(_inSheet(_prompt), findsOneWidget);
    await _tap(t, _inSheet('Kembali'));
    await _tap(t, _inSheet('Batal'));
    expect(find.byType(BottomSheet), findsNothing);
    expect(api.reports, isEmpty);
    expect((await services.sessions.get('sesi-laporan'))!.lastReportId, isNull);
  });

  testWidgets('WF-T09 · offline lalu retry identik, satu request per ketukan ganda, UUID baru untuk form baru', (
    t,
  ) async {
    final first = Completer<String>();
    final api = ScriptedApi(untilLimit)..reportReply = () => first.future;
    final services = await testServices(api);
    await _open(t, services);
    await _choose(t, ReportReason.harmful);
    await _tap(t, _inSheet('Sertakan cuplikan teks'));
    final send = t
        .widget<PrimaryButton>(find.ancestor(of: _inSheet('Kirim laporan'), matching: find.byType(PrimaryButton)))
        .onPressed!;
    send();
    send();
    await _pump(t);
    expect(_inSheet('Mengirim…'), findsOneWidget);
    expect(api.reports, hasLength(1));
    first.completeError(_offline);
    await _pump(t);
    expect(_inSheet(_prompt), findsOneWidget);
    expect(_inSheet(ReportReason.harmful.label), findsOneWidget);
    expect((await services.sessions.get('sesi-laporan'))!.lastReportId, isNull);
    api.reportReply = () => _receipt;
    await _tap(t, _inSheet('Coba lagi'));
    expect(api.reports, hasLength(2));
    expect(api.reports.last, api.reports.first);
    await _tap(t, _inSheet('Kembali'));
    await _menu(t, false);
    await _choose(t, ReportReason.irrelevant);
    expect(t.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    api.reportReply = () => 'RPT-baru';
    await _tap(t, _inSheet('Kirim laporan'));
    expect(api.reports.last['clientReportId'], isNot(api.reports.first['clientReportId']));
    expect((await services.sessions.get('sesi-laporan'))!.lastReportId, 'RPT-baru');
  });

  testWidgets('nomor tetap terlihat saat penyimpanan gagal dan retry lokal tidak mengirim ulang', (t) async {
    final api = ScriptedApi(untilLimit)..reportReply = () => _receipt;
    final repo = _FailFirstReference();
    final services = AppServices(settings: (await testServices(api)).settings, sessions: repo, api: api);
    await _open(t, services);
    await _choose(t, ReportReason.offensive);
    await _tap(t, _inSheet('Kirim laporan'));
    expect(_inSheet(_receipt), findsOneWidget);
    expect((await repo.get('sesi-laporan'))!.lastReportId, isNull);
    await _tap(t, _inSheet('Coba simpan lagi'));
    expect(api.reports, hasLength(1));
    expect((await repo.get('sesi-laporan'))!.lastReportId, _receipt);
  });
}
