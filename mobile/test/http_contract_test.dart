import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tampt/core/theme/tampt_theme.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/features/session/status_views.dart';

import 'support/test_app.dart';

Map<String, dynamic> _object(Object? value) =>
    (value as Map).cast<String, dynamic>();

Map<String, dynamic> _readContract(String name) =>
    _object(jsonDecode(File('../contracts/$name.json').readAsStringSync()));

Iterable<Map<String, dynamic>> _cases(
  Map<String, dynamic> contract,
  String group,
) => (contract[group] as List).map(_object);

ComposeRequest _composeRequest(Map<String, dynamic> wire) => ComposeRequest(
  requestId: wire['requestId'] as String,
  intent: ComposeIntent.values.byName(wire['intent'] as String),
  purpose: Purpose.fromWire(wire['purpose'] as String),
  depth: Depth.fromWire(wire['depth'] as String),
  initialInput: wire['initialInput'] as String,
  turns: (wire['turns'] as List).map(_object).indexed.map((entry) {
    final (index, turn) = entry;
    return Turn(
      position: index + 1,
      questionId: turn['questionId'] as String,
      field: turn['field'] as String,
      question: turn['question'] as String,
      outcome: TurnOutcome.values.byName(turn['outcome'] as String),
      answer: turn['answer'] as String?,
    );
  }).toList(),
);

HttpComposeApi _httpApi(Future<http.Response> Function(http.Request) handler) =>
    HttpComposeApi(
      baseUrl: 'http://tampt.test',
      installId: 'install-fixture',
      client: MockClient(handler),
    );

http.Response _jsonResponse(
  Map<String, dynamic> data, {
  int status = 200,
  Map<String, String>? headers,
}) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8', ...?headers},
);

Future<ApiException> _failureOf(Future<ComposeResponse> request) async {
  try {
    await request;
  } on ApiException catch (error) {
    return error;
  }
  fail('Permintaan dalam fixture seharusnya gagal');
}

Future<void> _expectErrorTitle(
  WidgetTester tester,
  ApiException error,
  String title,
) async {
  setPhoneSize(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTamptTheme(Brightness.light),
      home: Scaffold(
        body: ErrorView(
          error: error,
          onBack: () {},
          onRetry: () {},
          onEditInput: () {},
        ),
      ),
    ),
  );
  expect(find.text(title), findsOneWidget);
}

Future<String> _sendReport(ComposeApi api, Map<String, dynamic> request) =>
    api.report(
      clientReportId: request['clientReportId'] as String,
      outputRef: request['outputRef'] as String,
      outputKind: request['outputKind'] as String,
      reason: ReportReason.values.singleWhere(
        (reason) => reason.wire == request['reason'],
      ),
      excerpt: request['excerpt'] as String?,
    );

void main() {
  setUpAll(loadAppFonts);
  final compose = _readContract('compose');
  final reports = _readContract('reports');

  test('timeout Flutter memberi waktu backend mengembalikan MODEL_TIMEOUT', () {
    final timeouts = _object(compose['timeouts']);
    expect(HttpComposeApi.timeout.inSeconds, timeouts['clientSeconds']);
    expect(HttpComposeApi.timeout.inSeconds, greaterThan(timeouts['geminiSeconds']));
  });

  for (final sample in _cases(compose, 'success')) {
    test('kontrak compose ${sample['name']}', () async {
      final request = _object(sample['request']);
      final expected = _object(sample['response']);
      final api = _httpApi((sent) async {
        expect(sent.url.path, '/v1/compose');
        expect(jsonDecode(sent.body), request);
        return _jsonResponse(expected, status: sample['status'] as int);
      });

      final response = await api.compose(_composeRequest(request));
      expect(response.requestId, expected['requestId']);
      expect(response.purposeResolved.wire, expected['purposeResolved']);
      final question = response.question;
      final result = response.result;
      expect(question?.toJson()?..remove('outputRef'), expected['question']);
      expect(result?.toJson()?..remove('outputRef'), expected['result']);
      expect(question?.outputRef ?? result?.outputRef, response.requestId);
    });
  }

  for (final sample in _cases(compose, 'errors')) {
    testWidgets('kontrak kegagalan HTTP ${sample['name']}', (tester) async {
      final expected = _object(sample['response']);
      final details = _object(expected['error']);
      final headers = (sample['headers'] as Map?)?.cast<String, String>();
      final api = _httpApi(
        (_) async => _jsonResponse(
          expected,
          status: sample['status'] as int,
          headers: headers,
        ),
      );
      final failure = await _failureOf(
        api.compose(_composeRequest(_object(sample['request']))),
      );
      expect(failure.code, details['code']);
      expect(failure.kind.name, sample['failureKind']);
      expect(failure.message, details['message']);
      expect(failure.retryAfter?.inSeconds.toString(), headers?['retry-after']);
      await _expectErrorTitle(tester, failure, sample['uiTitle'] as String);
    });
  }

  for (final sample in _cases(compose, 'clientErrors')) {
    testWidgets('kontrak kegagalan klien ${sample['code']}', (tester) async {
      final api = _httpApi(
        (_) async => switch (sample['code']) {
          'OFFLINE' => throw http.ClientException('koneksi uji terputus'),
          'CLIENT_TIMEOUT' => throw TimeoutException('timeout uji'),
          'BAD_RESPONSE' => http.Response('Respons rusak', 200),
          _ => fail('Fixture kesalahan klien tidak dikenal'),
        },
      );
      final request = _object(_cases(compose, 'success').first['request']);
      final failure = await _failureOf(api.compose(_composeRequest(request)));
      expect(failure.code, sample['code']);
      expect(failure.kind.name, sample['failureKind']);
      expect(failure.message, sample['message']);
      await _expectErrorTitle(tester, failure, sample['uiTitle'] as String);
    });
  }

  test('semua alasan laporan dan label cocok dengan kontrak', () {
    expect({
      for (final reason in ReportReason.values) reason.wire: reason.label,
    }, reports['reasons']);
  });

  for (final sample in _cases(reports, 'cases')) {
    test(
      'kontrak laporan ${sample['name']} dan retry dengan UUID yang sama',
      () async {
        final request = _object(sample['request']);
        final expected = _object(sample['response']);
        var calls = 0;
        final api = _httpApi((sent) async {
          expect(sent.url.path, '/v1/reports');
          expect(jsonDecode(sent.body), request);
          if (++calls == 1) {
            throw TimeoutException('respons laporan uji terlambat');
          }
          return _jsonResponse(expected);
        });

        await expectLater(
          _sendReport(api, request),
          throwsA(
            isA<ApiException>().having(
              (error) => error.code,
              'kode',
              'CLIENT_TIMEOUT',
            ),
          ),
        );
        expect(await _sendReport(api, request), expected['reportId']);
        expect(calls, 2);
      },
    );
  }

  for (final malformed in [
    {'reportId': 'rep-uji'},
    {'schemaVersion': 2, 'reportId': 'rep-uji'},
    {'schemaVersion': 1, 'reportId': 123},
    {'schemaVersion': 1, 'reportId': ' '},
  ]) {
    test('tolak respons laporan cacat $malformed', () async {
      final api = _httpApi((_) async => _jsonResponse(malformed));
      final request = _object(_cases(reports, 'cases').first['request']);
      await expectLater(
        _sendReport(api, request),
        throwsA(same(ApiException.badResponse)),
      );
    });
  }
}
