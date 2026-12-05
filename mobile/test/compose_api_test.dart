import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';

const _question = {
  'id': 'q1',
  'field': 'output_format',
  'text': 'Mau belajar dengan cara apa?',
  'options': ['Latihan', 'Ringkasan'],
};

const _questionResponse = {
  'schemaVersion': 1,
  'requestId': 'request-uji',
  'purposeResolved': 'learning',
  'kind': 'question',
  'question': _question,
};

const _result = {
  'prompt': 'Buat latihan graf.',
  'readiness': 'ready',
  'unresolved': [],
  'refinements': ['Topik ditetapkan'],
};

const _resultResponse = {
  'schemaVersion': 1,
  'requestId': 'request-uji',
  'purposeResolved': 'learning',
  'kind': 'result',
  'result': _result,
};

final _badResponse = isA<ApiException>()
    .having((e) => e.kind, 'kind', ApiFailureKind.model)
    .having((e) => e.code, 'code', 'BAD_RESPONSE');

const _request = ComposeRequest(
  requestId: 'request-uji',
  intent: ComposeIntent.next,
  purpose: Purpose.learning,
  depth: Depth.balanced,
  initialInput: 'Latihan graf',
  turns: [],
);

HttpComposeApi _api(http.Response response) => HttpComposeApi(
  baseUrl: 'http://backend.test',
  installId: 'install-uji',
  client: MockClient((_) async => response),
);

void main() {
  test('baca pertanyaan dan pertahankan referensi keluarannya', () {
    final response = ComposeResponse.fromJson(_questionResponse);
    expect(response.requestId, 'request-uji');
    expect(response.purposeResolved, ResolvedPurpose.learning);
    expect(response.question!.options, ['Latihan', 'Ringkasan']);
    expect(response.question!.outputRef, response.requestId);
    expect(response.result, isNull);
  });

  test('baca hasil siap dan hasil yang masih membutuhkan isian', () {
    final ready = ComposeResponse.fromJson(_resultResponse);
    expect(ready.result!.readiness, Readiness.ready);
    expect(ready.result!.outputRef, ready.requestId);
    expect(ready.question, isNull);

    final pending = ComposeResponse.fromJson({
      ..._resultResponse,
      'result': {
        ..._result,
        'prompt': 'Ringkas [[TEKS_SUMBER]].',
        'readiness': 'needs_input',
        'unresolved': [
          {
            'field': 'source_text',
            'label': 'Teks sumber',
            'placeholder': '[[TEKS_SUMBER]]',
          },
        ],
      },
    });
    expect(pending.result!.readiness, Readiness.needsInput);
    expect(pending.result!.unresolved.single.placeholder, '[[TEKS_SUMBER]]');
  });

  final invalid = <String, Map<String, dynamic>>{
    'versi hilang': {..._questionResponse}..remove('schemaVersion'),
    'versi baru': {..._questionResponse, 'schemaVersion': 2},
    'versi desimal': {..._questionResponse, 'schemaVersion': 1.0},
    'ID kosong': {..._questionResponse, 'requestId': ' '},
    'tujuan hilang': {..._questionResponse}..remove('purposeResolved'),
    'tujuan tak dikenal': {..._questionResponse, 'purposeResolved': 'lain'},
    'kind tak dikenal': {..._questionResponse, 'kind': 'lain'},
    'dua varian sekaligus': {..._questionResponse, 'result': _result},
    'pertanyaan hilang': {..._questionResponse}..remove('question'),
    'pertanyaan tanpa field': {
      ..._questionResponse,
      'question': {..._question}..remove('field'),
    },
    'pertanyaan kosong': {
      ..._questionResponse,
      'question': {..._question, 'text': ' '},
    },
    'opsi bukan string': {
      ..._questionResponse,
      'question': {
        ..._question,
        'options': ['A', 2],
      },
    },
    'hasil hilang': {..._resultResponse}..remove('result'),
    'prompt hilang': {
      ..._resultResponse,
      'result': {..._result}..remove('prompt'),
    },
    'readiness tak dikenal': {
      ..._resultResponse,
      'result': {..._result, 'readiness': 'lain'},
    },
    'needs_input tanpa isian': {
      ..._resultResponse,
      'result': {..._result, 'readiness': 'needs_input'},
    },
    'isian tidak muncul di prompt': {
      ..._resultResponse,
      'result': {
        ..._result,
        'readiness': 'needs_input',
        'unresolved': [
          {
            'field': 'source_text',
            'label': 'Teks sumber',
            'placeholder': '[[TEKS_SUMBER]]',
          },
        ],
      },
    },
    'refinement bukan string': {
      ..._resultResponse,
      'result': {
        ..._result,
        'refinements': [false],
      },
    },
  };

  for (final entry in invalid.entries) {
    test('tolak respons dengan ${entry.key}', () {
      expect(
        () => ComposeResponse.fromJson(entry.value),
        throwsA(_badResponse),
      );
    });
  }

  test('JSON yang tidak bisa dibaca tetap BAD_RESPONSE', () async {
    await expectLater(
      _api(http.Response('bukan JSON', 200)).compose(_request),
      throwsA(_badResponse),
    );
  });

  test('bentuk error HTTP yang salah menjadi BAD_RESPONSE', () async {
    await expectLater(
      _api(http.Response('{"error": 7}', 502)).compose(_request),
      throwsA(_badResponse),
    );
  });

  test('respons kuota yang sah mempertahankan Retry-After', () async {
    final api = _api(
      http.Response(
        '{"error":{"code":"RATE_LIMITED","message":"Batas tercapai."}}',
        429,
        headers: {'retry-after': '90'},
      ),
    );
    await expectLater(
      api.compose(_request),
      throwsA(
        isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiFailureKind.quota)
            .having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 90),
            ),
      ),
    );
  });
}
