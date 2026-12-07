import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tampt/core/external_links.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/db/tampt_database.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/data/session_repository.dart';

Future<SessionRepository> memoryRepository() async {
  sqfliteFfiInit();
  final db = await TamptDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath, singleInstance: false);
  return SessionRepository(db);
}

typedef Responder = FutureOr<ComposeResponse> Function(ComposeRequest req);

/// Jalankan parser HTTP aplikasi dengan respons mentah atau tertunda dari tes.
HttpComposeApi scriptedHttpApi(FutureOr<http.Response> Function(http.Request) reply) => HttpComposeApi(
      baseUrl: 'http://tampt.test',
      installId: 'install-fixture',
      client: MockClient((request) async => reply(request)),
    );

http.Response jsonHttpResponse(Map<String, dynamic> data, {int status = 200, Map<String, String>? headers}) =>
    http.Response(jsonEncode(data), status, headers: {'content-type': 'application/json; charset=utf-8', ...?headers});

/// API tiruan yang mencatat request dan menjawab sesuai [responder].
class ScriptedApi implements ComposeApi {
  ScriptedApi(this.responder);
  Responder responder;
  final requests = <ComposeRequest>[];
  final reports = <Map<String, Object?>>[];
  FutureOr<String> Function()? reportReply;

  @override
  Future<ComposeResponse> compose(ComposeRequest req) async {
    requests.add(req);
    return responder(req);
  }

  @override
  Future<String> report({
    required String clientReportId,
    required String outputRef,
    required String outputKind,
    required ReportReason reason,
    String? excerpt,
  }) async {
    reports.add({
      'clientReportId': clientReportId,
      'outputRef': outputRef,
      'kind': outputKind,
      'reason': reason,
      'excerpt': excerpt,
    });
    return reportReply == null ? 'rep-test' : await reportReply!();
  }
}

ComposeResponse question(ComposeRequest req, {String field = 'output_format', List<String> options = const ['A', 'B']}) =>
    ComposeResponse(
      requestId: req.requestId,
      purposeResolved: ResolvedPurpose.learning,
      question: Question(
        id: 'q${req.turns.length + 1}',
        field: '${field}_${req.turns.length + 1}',
        text: 'Pertanyaan ${req.turns.length + 1}?',
        options: options,
        outputRef: req.requestId,
      ),
    );

ComposeResponse result(ComposeRequest req, {String prompt = 'Prompt jadi', List<Unresolved> unresolved = const [], String? requestId}) =>
    ComposeResponse(
      requestId: requestId ?? req.requestId,
      purposeResolved: ResolvedPurpose.learning,
      result: ComposeResult(
        prompt: prompt,
        readiness: unresolved.isEmpty ? Readiness.ready : Readiness.needsInput,
        unresolved: unresolved,
        refinements: const ['Format ditetapkan'],
        outputRef: requestId ?? req.requestId,
      ),
    );

/// Meniru aturan batas mode di server: bertanya sampai batas lalu hasil.
ComposeResponse untilLimit(ComposeRequest req) {
  if (req.intent == ComposeIntent.finalize || req.turns.length >= req.depth.limit) return result(req);
  return question(req);
}

/// Penyimpanan sesi di memori untuk tes widget (I/O SQLite sungguhan tidak selesai di zona fake-async).
class MemorySessionStore implements SessionStore {
  final _items = <String, Session>{};

  @override
  Future<List<Session>> list() async =>
      _items.values.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  @override
  Future<Session?> get(String id) async => _items[id];

  @override
  Future<bool> save(Session s, {bool allowCreate = false}) async {
    if (!_items.containsKey(s.id) && !allowCreate) return false;
    final storedId = _items[s.id]?.lastReportId;
    _items[s.id] = storedId == null || storedId == s.lastReportId
        ? s
        : s.copyWith(lastReportId: storedId, updatedAt: s.updatedAt);
    return true;
  }

  @override
  Future<void> patch(String id, Map<String, Object?> values) async {
    final s = _items[id];
    if (s == null) return;
    var next = s;
    if (values.containsKey('draft_answer')) next = next.copyWith(draftAnswer: values['draft_answer'] as String?);
    if (values.containsKey('edited_prompt')) next = next.copyWith(editedPrompt: values['edited_prompt'] as String?);
    if (values.containsKey('depth')) next = next.copyWith(depth: Depth.fromWire(values['depth'] as String?));
    if (values.containsKey('last_report_id')) next = next.copyWith(lastReportId: values['last_report_id'] as String);
    _items[id] = next;
  }

  @override
  Future<void> delete(String id) async => _items.remove(id);

  @override
  Future<void> deleteAll() async => _items.clear();
}

/// Pembuka tautan tiruan untuk menguji pemanggilan `url_launcher` dan jalur fallback.
class FakeLinkLauncher implements ExternalLinkLauncher {
  FakeLinkLauncher({this.result = true, this.onOpen});

  bool result;
  FutureOr<bool> Function(Uri uri)? onOpen;
  final opened = <Uri>[];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    if (onOpen != null) return onOpen!(uri);
    return result;
  }
}
