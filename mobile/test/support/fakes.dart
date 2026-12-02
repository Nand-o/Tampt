import 'dart:async';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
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

/// API tiruan yang mencatat request dan menjawab sesuai [responder].
class ScriptedApi implements ComposeApi {
  ScriptedApi(this.responder);
  Responder responder;
  final requests = <ComposeRequest>[];
  final reports = <Map<String, Object?>>[];

  @override
  Future<ComposeResponse> compose(ComposeRequest req) async {
    requests.add(req);
    return responder(req);
  }

  @override
  Future<String> report({
    required String outputRef,
    required String outputKind,
    required ReportReason reason,
    String? excerpt,
  }) async {
    reports.add({'outputRef': outputRef, 'kind': outputKind, 'reason': reason, 'excerpt': excerpt});
    return 'rep-test';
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

ComposeResponse result(ComposeRequest req, {String prompt = 'Prompt jadi', List<Unresolved> unresolved = const []}) =>
    ComposeResponse(
      requestId: req.requestId,
      purposeResolved: ResolvedPurpose.learning,
      result: ComposeResult(
        prompt: prompt,
        readiness: unresolved.isEmpty ? Readiness.ready : Readiness.needsInput,
        unresolved: unresolved,
        refinements: const ['Format ditetapkan'],
        outputRef: req.requestId,
      ),
    );

/// Meniru aturan batas mode di server: bertanya sampai batas lalu hasil.
ComposeResponse untilLimit(ComposeRequest req) {
  if (req.intent == ComposeIntent.finalize || req.turns.length >= req.depth.limit) return result(req);
  return question(req);
}
