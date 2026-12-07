import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tampt/app_services.dart';
import 'package:tampt/core/widgets/controls.dart';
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

class _FlakySessionStore extends MemorySessionStore {
  bool canSave = true;
  bool canRead = true;

  @override
  Future<bool> save(Session session, {bool allowCreate = false}) async {
    if (!canSave) throw StateError('Penyimpanan uji sedang tidak tersedia');
    return super.save(session, allowCreate: allowCreate);
  }

  @override
  Future<Session?> get(String id) async {
    if (!canRead) throw StateError('Sesi uji belum bisa dibaca');
    return super.get(id);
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

Future<TextEditingController> _openResultEditor(WidgetTester t, AppServices services) async {
  setPhoneSize(t);
  await t.pumpWidget(testApp(services));
  await settle(t);
  await t.enterText(find.byType(TextField), 'Latihan graf');
  await t.tap(find.text('Lanjut'));
  await settle(t);
  await t.tap(find.text('Edit'));
  await t.pump();
  return t.widget<TextField>(find.byType(TextField)).controller!;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('input kosong mendapat umpan balik tanpa request', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    await t.pumpWidget(testApp(await testServices(api)));
    await settle(t);
    await t.enterText(find.byType(TextField), '   \t\n');
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.text('Tulis dulu idemu, atau pilih salah satu contoh.'), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('Beranda menghitung 3.000 code point pada teks yang dikirim', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(result);
    await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
    await settle(t);
    final input = '${'x' * 2996}😀👩‍💻';

    await t.enterText(find.byType(TextField), '${input}x');
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(api.requests, isEmpty);

    await t.enterText(find.byType(TextField), '  $input  ');
    await settle(t);
    expect(find.text('3.000/3.000'), findsOneWidget);
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(api.requests.single.initialInput, input);
  });

  for (final withOption in [false, true]) {
    testWidgets('batas 600/601 untuk ${withOption ? 'opsi dan catatan' : 'catatan saja'}', (t) async {
      setPhoneSize(t);
      const option = 'A😀';
      final api = ScriptedApi((request) => request.turns.isEmpty
          ? question(request, options: withOption ? const [option] : const [])
          : result(request));
      await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Latihan graf');
      await t.tap(find.text('Lanjut'));
      await settle(t);
      if (withOption) {
        await t.tap(find.text(option));
        await settle(t);
      }

      final noteLimit = withOption ? 595 : 600;
      final note = withOption ? 'x' * noteLimit : '${'x' * (noteLimit - 4)}😀👩‍💻';
      final field = find.byType(TextField);
      final next = find.widgetWithText(PrimaryButton, 'Lanjut');
      final finalize = find.widgetWithText(StagePill, 'Buat sekarang');
      await t.enterText(field, '${note}x');
      await settle(t);
      expect(t.widget<PrimaryButton>(next).onPressed, isNull);
      expect(t.widget<StagePill>(finalize).onPressed, isNull);
      expect(find.text('${noteLimit + 1}/$noteLimit'), findsOneWidget);
      await t.tap(next);
      await t.tap(finalize);
      await settle(t);
      expect(api.requests, hasLength(1));

      await t.enterText(field, '  $note  ');
      await settle(t);
      expect(find.text('$noteLimit/$noteLimit'), findsOneWidget);
      expect(t.widget<PrimaryButton>(next).onPressed, isNotNull);
      expect(t.widget<StagePill>(finalize).onPressed, isNotNull);
      await t.tap(withOption ? finalize : next);
      await settle(t);
      expect(api.requests, hasLength(2));
      expect(api.requests.last.intent, withOption ? ComposeIntent.finalize : ComposeIntent.next);
      expect(api.requests.last.turns.single.answer, withOption ? '$option — $note' : note);
    });
  }

  testWidgets('HTTP 413 dari proksi menampilkan pesan ukuran dan menjaga ide', (t) async {
    setPhoneSize(t);
    final api = scriptedHttpApi((_) => http.Response('<html>Payload Too Large</html>', 413));
    final services = await testServices(api, prefs: {'notice_version': 1});
    const input = 'Bantu aku belajar graf';
    await t.pumpWidget(testApp(services));
    await settle(t);
    await t.enterText(find.byType(TextField), input);
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.text('Permintaan terlalu besar'), findsOneWidget);
    expect(find.text('Ukuran permintaan melebihi batas.'), findsOneWidget);
    expect((await services.sessions.list()).single.initialInput, input);

    await t.tap(find.text('Ubah permintaan'));
    await settle(t);
    final editor = find.byType(TextField);
    expect(t.widget<TextField>(editor).controller!.text, input);
    final textAtLimit = '${'x' * 2996}😀👩‍💻';
    final save = find.widgetWithText(PrimaryButton, 'Simpan');
    await t.enterText(editor, '${textAtLimit}x');
    await settle(t);
    expect(t.widget<PrimaryButton>(save).onPressed, isNull);
    await t.enterText(editor, '  $textAtLimit  ');
    await settle(t);
    expect(find.text('3.000/3.000'), findsOneWidget);
    expect(t.widget<PrimaryButton>(save).onPressed, isNotNull);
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

  testWidgets('ekspor mengirim teks persis dan label salin menunggu clipboard', (t) async {
    final services = await testServices(ScriptedApi(result), prefs: {'notice_version': 1});
    final editor = await _openResultEditor(t, services);
    const edited = '  Baris 😀\r\n[[TEKS_SUMBER]]\r\nAkhir  ';
    editor.text = edited;
    await t.pump();

    final clipboard = Completer<void>();
    Object? copied;
    Object? shared;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments;
        await clipboard.future;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), (call) async {
      expect(call.method, 'share');
      shared = call.arguments;
      return '';
    });

    await t.tap(find.text('Salin prompt'));
    await t.pump();
    expect(copied, {'text': edited});
    expect(find.text('Prompt disalin'), findsNothing);
    clipboard.complete();
    await t.pump();
    expect(find.text('Prompt disalin'), findsOneWidget);

    await t.tap(find.byTooltip('Bagikan'));
    await t.pump();
    expect(shared, {'text': edited});
    expect(editor.text, edited);
    expect(find.textContaining('1 bagian masih kosong'), findsOneWidget);
    expect(find.textContaining('Diedit'), findsOneWidget);

    editor.text += '!';
    await t.pump();
    expect(find.text('Salin prompt'), findsOneWidget);
  });

  testWidgets('clipboard gagal tanpa menampilkan konfirmasi salin', (t) async {
    final services = await testServices(ScriptedApi(result), prefs: {'notice_version': 1});
    await _openResultEditor(t, services);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') throw PlatformException(code: 'uji');
      return null;
    });

    await t.tap(find.text('Salin prompt'));
    await t.pump();
    expect(find.text('Prompt disalin'), findsNothing);
    expect(find.text('Gagal menyalin. Coba lagi atau gunakan Bagikan.'), findsOneWidget);
  });

  testWidgets('teks kosong menonaktifkan ekspor dan hasil asli bisa dipulihkan', (t) async {
    final services = await testServices(ScriptedApi(result), prefs: {'notice_version': 1});
    final editor = await _openResultEditor(t, services);
    final original = editor.text;
    editor.text = ' \r\n\t';
    await t.pump();

    final copy = find.widgetWithText(PrimaryButton, 'Salin prompt');
    final share = find.ancestor(of: find.byTooltip('Bagikan'), matching: find.byType(SunkenIconButton));
    expect(t.widget<PrimaryButton>(copy).onPressed, isNull);
    expect(t.widget<SunkenIconButton>(share).onPressed, isNull);
    expect(find.text('Siap digunakan'), findsNothing);
    expect(find.text('Prompt masih kosong. Tulis atau pulihkan teks dulu.'), findsOneWidget);
    await t.tap(find.text('Pulihkan hasil asli'));
    await t.pump();
    expect(editor.text, original);
    expect(t.widget<PrimaryButton>(copy).onPressed, isNotNull);
    expect(find.textContaining('Diedit'), findsNothing);
  });

  testWidgets('autosave menyimpan ketikan saat aplikasi masuk latar', (t) async {
    final services = await testServices(ScriptedApi(result), prefs: {'notice_version': 1});
    final editor = await _openResultEditor(t, services);
    const edited = '  Perubahan sebelum jeda 😀\r\n';
    editor.text = edited;
    await t.pump(const Duration(milliseconds: 250));
    expect((await services.sessions.list()).single.currentPrompt, isNot(edited));

    final messenger = t.binding.defaultBinaryMessenger;
    Future<void> sendLifecycle(String state) => messenger.handlePlatformMessage(
          SystemChannels.lifecycle.name,
          const StringCodec().encodeMessage('AppLifecycleState.$state'),
          null,
        );
    await sendLifecycle('paused');
    try {
      await t.pump();
      expect((await services.sessions.list()).single.currentPrompt, edited);
    } finally {
      await sendLifecycle('resumed');
    }

    editor.text = 'Ketikan pertama';
    await t.pump(const Duration(milliseconds: 250));
    editor.text = 'Ketikan terakhir';
    await t.pump(const Duration(milliseconds: 499));
    expect((await services.sessions.list()).single.currentPrompt, edited);
    await t.pump(const Duration(milliseconds: 1));
    expect((await services.sessions.list()).single.currentPrompt, 'Ketikan terakhir');
  });

  testWidgets('kembali segera menyimpan ketikan yang kemudian terlihat di Riwayat', (t) async {
    final services = await testServices(ScriptedApi(result), prefs: {'notice_version': 1});
    final editor = await _openResultEditor(t, services);
    const edited = '  Ketikan terakhir 😀\r\n';
    editor.text = edited;
    await t.tap(find.byTooltip('Kembali'));
    await t.pump();
    expect((await services.sessions.list()).single.currentPrompt, edited);

    await settle(t);
    await t.tap(find.text('Riwayat'));
    await settle(t);
    await t.tap(find.textContaining('Latihan graf'));
    await settle(t);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, edited);
  });

  testWidgets('tombol kembali Android menyimpan perubahan tanpa menunggu debounce', (t) async {
    final services = await testServices(ScriptedApi(result), prefs: {'notice_version': 1});
    final editor = await _openResultEditor(t, services);
    const edited = '  Draf sebelum kembali dari Android\r\n';
    editor.text = edited;
    await t.binding.handlePopRoute();
    await t.pump();
    expect((await services.sessions.list()).single.currentPrompt, edited);
  });

  testWidgets('dua ketukan cepat pada Lanjut hanya mengirim satu jawaban', (t) async {
    setPhoneSize(t);
    final response = Completer<ComposeResponse>();
    final api = ScriptedApi((request) => request.turns.isEmpty ? question(request) : response.future);
    await t.pumpWidget(testApp(await testServices(api, prefs: {'notice_version': 1})));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Latihan graf');
    await t.tap(find.text('Lanjut'));
    await settle(t);
    await t.tap(find.text('A'));
    await settle(t);

    await t.tap(find.text('Lanjut'));
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(api.requests, hasLength(2));
    expect(api.requests.last.turns.single.answer, 'A');
    response.complete(result(api.requests.last));
    await settle(t);
    expect(find.text('Siap digunakan'), findsOneWidget);
  });

  http.Response resultResponse(String requestId) => jsonHttpResponse({
        'schemaVersion': 1,
        'requestId': requestId,
        'purposeResolved': 'learning',
        'kind': 'result',
        'result': {'prompt': 'Buat latihan graf.', 'readiness': 'ready'},
      });

  for (final (scenario, title, failure) in [
    ('JSON rusak', 'Gangguan respons', (String _) => http.Response('{"schemaVersion":', 200)),
    ('ID respons salah', 'Gangguan respons', (String _) => resultResponse('request-lain')),
    ('MODEL_TIMEOUT', 'Terlalu lama', (String requestId) => jsonHttpResponse({
      'schemaVersion': 1,
      'requestId': requestId,
      'error': {'code': 'MODEL_TIMEOUT', 'message': 'Model terlalu lama merespons. Coba lagi.'},
    }, status: 504)),
  ]) {
    testWidgets('respons tertunda $scenario mempertahankan jawaban untuk retry HTTP', (t) async {
      setPhoneSize(t);
      final gate = Completer<http.Response>();
      final requests = <Map<String, dynamic>>[];
      final api = scriptedHttpApi((sent) {
        expect(sent.url.path, '/v1/compose');
        final request = jsonDecode(sent.body) as Map<String, dynamic>;
        requests.add(request);
        final requestId = request['requestId'] as String;
        return switch (requests.length) {
          1 => jsonHttpResponse({
            'schemaVersion': 1,
            'requestId': requestId,
            'purposeResolved': 'learning',
            'kind': 'question',
            'question': {'id': 'q1', 'field': 'level', 'text': 'Sejauh mana kamu memahami materi?', 'options': ['Pemula']},
          }),
          2 => gate.future,
          _ => resultResponse(requestId),
        };
      });
      final services = await testServices(api, prefs: {'notice_version': 1});
      await t.pumpWidget(testApp(services));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Latihan graf');
      await t.tap(find.text('Lanjut'));
      await settle(t);
      await t.tap(find.text('Pemula'));
      await settle(t);
      await t.tap(find.text('Buat sekarang'));
      await settle(t);

      expect(find.text('Menyusun prompt'), findsOneWidget);
      expect(requests, hasLength(2));
      final failed = requests.last;
      final pending = (await services.sessions.list()).single;
      expect(pending.pendingAction?.intent, ComposeIntent.finalize);
      expect(pending.pendingAction?.activeAnswer, 'Pemula');
      expect(pending.turns, isEmpty);

      gate.complete(failure(failed['requestId'] as String));
      await settle(t);
      expect(find.text(title), findsOneWidget);
      expect((await services.sessions.list()).single.pendingAction?.activeAnswer, 'Pemula');

      await t.tap(find.text('Coba lagi'));
      await settle(t);
      expect(find.text('Siap digunakan'), findsOneWidget);
      expect(requests, hasLength(3));
      final retried = requests.last;
      expect(retried['requestId'], isNot(failed['requestId']));
      expect({...retried}..remove('requestId'), {...failed}..remove('requestId'));
      final saved = (await services.sessions.list()).single;
      expect(saved.pendingAction, isNull);
      expect(saved.turns.single.answer, 'Pemula');
    });
  }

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

  for (final (failure, message, primaryAction) in const [
    (ApiException(ApiFailureKind.timeout, 'CLIENT_TIMEOUT', 'Timeout'),
      'Penyusunan terlalu lama. Idemu tetap tersimpan.', 'Coba lagi'),
    (ApiException(ApiFailureKind.quota, 'RATE_LIMITED', 'Batas tercapai'),
      'Batas penyusunan tercapai. Coba lagi nanti.', 'Coba lagi'),
    (ApiException(ApiFailureKind.access, 'APP_CHECK_REQUIRED', 'Akses ditolak'),
      'Tampt belum bisa memverifikasi aplikasi ini.', 'Coba lagi'),
    (ApiException(ApiFailureKind.invalid, 'INVALID_INPUT', 'Periksa jawabanmu.'),
      'Periksa jawabanmu.', 'Ubah permintaan'),
    (ApiException(ApiFailureKind.model, 'MODEL_UNAVAILABLE', 'Model terganggu'),
      'Layanan sedang bermasalah. Idemu tetap tersimpan.', 'Coba lagi'),
  ]) {
    testWidgets('${failure.code} memakai jalur pemulihan yang mempertahankan draf', (t) async {
      setPhoneSize(t);
      final api = ScriptedApi((request) {
        if (request.turns.isEmpty) return question(request);
        throw failure;
      });
      final services = await testServices(api, prefs: {'notice_version': 1});
      await t.pumpWidget(testApp(services));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Latihan graf');
      await t.tap(find.text('Lanjut'));
      await settle(t);
      await t.tap(find.text('A'));
      await settle(t);
      await t.tap(find.text('Lanjut'));
      await settle(t);
      expect(find.text(message), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, primaryAction), findsOneWidget);
      final saved = (await services.sessions.list()).single;
      expect(saved.initialInput, 'Latihan graf');
      expect(saved.draftAnswer, 'A');
      expect(saved.pendingAction!.activeAnswer, 'A');
      expect(saved.turns, isEmpty);
    });
  }

  testWidgets('aksi tertunda ditawarkan dari Riwayat setelah aplikasi dibuka ulang', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi((request) {
      if (request.turns.isEmpty) return question(request);
      throw const ApiException(ApiFailureKind.offline, 'OFFLINE', 'Terputus');
    });
    final services = await testServices(api, prefs: {'notice_version': 1});
    const input = 'Bantu belajar graf';

    await t.pumpWidget(testApp(services));
    await settle(t);
    await t.enterText(find.byType(TextField), input);
    await t.tap(find.text('Lanjut'));
    await settle(t);
    await t.tap(find.text('A'));
    await settle(t);
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.text('Gangguan koneksi'), findsOneWidget);
    final failed = api.requests.last;

    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(testApp(services));
    await settle(t);
    await t.tap(find.text('Riwayat'));
    await settle(t);
    await t.tap(find.text(input));
    await settle(t);
    expect(find.text('Penyusunan terakhir belum selesai.'), findsOneWidget);
    expect(api.requests, hasLength(2));

    await t.tap(find.text('Nanti'));
    await settle(t);
    expect(find.text(input), findsOneWidget);
    expect(api.requests, hasLength(2));
    await t.tap(find.text(input));
    await settle(t);
    api.responder = (request) => result(request);
    await t.tap(find.text('Coba lagi'));
    await settle(t);

    expect(find.text('Siap digunakan'), findsOneWidget);
    expect(api.requests, hasLength(3));
    expect(api.requests.last.requestId, isNot(failed.requestId));
    expect(api.requests.last.turns.single.answer, 'A');
    expect((await services.sessions.list()).single.turns.single.answer, 'A');
  });

  testWidgets('sesi yang hilang menawarkan jalan kembali ke Riwayat', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    final services = await testServices(api);
    await _seedHistory(services.sessions);
    await t.pumpWidget(testApp(services));
    await settle(t);
    await t.tap(find.text('Riwayat'));
    await settle(t);

    await services.sessions.delete('sesi-uji');
    await t.tap(find.text('Latihan graf'));
    await settle(t);
    expect(find.text('Sesi tidak ditemukan.'), findsOneWidget);
    await t.tap(find.text('Ke Riwayat'));
    await settle(t);
    expect(find.text('Belum ada riwayat'), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('gagal menyimpan sesi baru mempertahankan draf Beranda dan memungkinkan ulang', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    final settings = (await testServices(api, prefs: {'notice_version': 1})).settings;
    final sessions = _FlakySessionStore()..canSave = false;
    const input = 'Bantu belajar graf';
    await t.pumpWidget(testApp(AppServices(settings: settings, sessions: sessions, api: api)));
    await settle(t);
    await t.enterText(find.byType(TextField), input);
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(t.takeException(), isNull);
    expect(find.text('Draf belum bisa disimpan di HP ini. Coba lagi.'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, input);
    expect(settings.homeDraft, input);
    expect(api.requests, isEmpty);

    sessions.canSave = true;
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.text('Pertanyaan 1?'), findsOneWidget);
    expect((await sessions.list()).single.initialInput, input);
    expect(api.requests.single.initialInput, input);
  });

  testWidgets('gagal membaca sesi dapat dicoba lagi tanpa otomatis mengirim draf', (t) async {
    setPhoneSize(t);
    final api = ScriptedApi(untilLimit);
    final settings = (await testServices(api, prefs: {'notice_version': 1})).settings;
    final sessions = _FlakySessionStore()..canRead = false;
    await _seedHistory(sessions);
    await t.pumpWidget(testApp(AppServices(settings: settings, sessions: sessions, api: api)));
    await settle(t);
    await t.tap(find.text('Riwayat'));
    await settle(t);
    await t.tap(find.text('Latihan graf'));
    await settle(t);
    expect(find.text('Sesi belum bisa dibuka dari HP ini.'), findsOneWidget);
    expect(api.requests, isEmpty);

    sessions.canRead = true;
    await t.tap(find.text('Coba lagi'));
    await settle(t);
    expect(find.text('Draf tersimpan'), findsOneWidget);
    expect(api.requests, isEmpty);
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.text('Pertanyaan 1?'), findsOneWidget);
    expect(api.requests.single.initialInput, 'Latihan graf');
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
