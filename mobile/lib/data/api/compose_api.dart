import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models.dart';

/// Kategori kegagalan yang menentukan jalur pemulihan di UI (WF-07).
enum ApiFailureKind { offline, timeout, model, quota, blocked, access, invalid, disabled }

class ApiException implements Exception {
  const ApiException(this.kind, this.code, this.message, {this.retryAfter});
  static const badResponse = ApiException(
    ApiFailureKind.model,
    'BAD_RESPONSE',
    'Respons server tidak valid. Coba lagi.',
  );
  final ApiFailureKind kind;
  final String code;
  final String message;
  final Duration? retryAfter;

  @override
  String toString() => 'ApiException($code)';
}

class ComposeRequest {
  const ComposeRequest({
    required this.requestId,
    required this.intent,
    required this.purpose,
    required this.depth,
    required this.initialInput,
    required this.turns,
  });

  final String requestId;
  final ComposeIntent intent;
  final Purpose purpose;
  final Depth depth;
  final String initialInput;
  final List<Turn> turns;

  Map<String, dynamic> toJson() => {
        'schemaVersion': 1,
        'requestId': requestId,
        'intent': intent.name,
        'purpose': purpose.wire,
        'depth': depth.wire,
        'initialInput': initialInput,
        'turns': turns.map((t) => t.toWire()).toList(),
      };
}

class ComposeResponse {
  const ComposeResponse({required this.requestId, required this.purposeResolved, this.question, this.result});
  final String requestId;
  final ResolvedPurpose purposeResolved;
  final Question? question;
  final ComposeResult? result;

  factory ComposeResponse.fromJson(Map<String, dynamic> j) {
    try {
      final version = j['schemaVersion'];
      final requestId = j['requestId'] as String?;
      final purpose = ResolvedPurpose.fromWire(j['purposeResolved'] as String?);
      if (version is! int || version != 1 || requestId == null || requestId.trim().isEmpty || purpose == null) {
        throw ApiException.badResponse;
      }
      switch (j['kind']) {
        case 'question' when j['result'] == null:
          return ComposeResponse(
            requestId: requestId,
            purposeResolved: purpose,
            question: _parseQuestion((j['question'] as Map).cast(), requestId),
          );
        case 'result' when j['question'] == null:
          return ComposeResponse(
            requestId: requestId,
            purposeResolved: purpose,
            result: _parseResult((j['result'] as Map).cast(), requestId),
          );
        default:
          throw ApiException.badResponse;
      }
    } on TypeError {
      throw ApiException.badResponse;
    }
  }

  static Question _parseQuestion(Map<String, dynamic> data, String requestId) {
    final question = Question.fromJson(data, outputRef: requestId);
    // Pemeriksaan opsi juga menguji seluruh elemen dari list cast yang bersifat lazy.
    if (question.id.trim().isEmpty || question.field.trim().isEmpty || question.text.trim().isEmpty ||
        question.options.any((option) => option.trim().isEmpty)) {
      throw ApiException.badResponse;
    }
    return question;
  }

  static final _placeholderPattern = RegExp(r'^\[\[[A-Z0-9_]+\]\]$');

  static ComposeResult _parseResult(Map<String, dynamic> data, String requestId) {
    if (data['readiness'] != 'ready' && data['readiness'] != 'needs_input') {
      throw ApiException.badResponse;
    }
    final result = ComposeResult.fromJson(data, outputRef: requestId);
    if (result.prompt.trim().isEmpty || (result.readiness == Readiness.needsInput) != result.unresolved.isNotEmpty ||
        result.refinements.any((refinement) => refinement.isEmpty)) {
      throw ApiException.badResponse;
    }
    for (final item in result.unresolved) {
      if (item.field.trim().isEmpty || item.label.trim().isEmpty ||
          !_placeholderPattern.hasMatch(item.placeholder) || !result.prompt.contains(item.placeholder)) {
        throw ApiException.badResponse;
      }
    }
    return result;
  }
}

enum ReportReason {
  irrelevant('irrelevant', 'Tidak sesuai permintaan'),
  inaccurate('inaccurate', 'Tidak akurat atau mengarang fakta'),
  offensive('offensive', 'Menyinggung atau tidak pantas'),
  harmful('harmful', 'Berbahaya'),
  personalInfo('personal_info', 'Ada informasi pribadi'),
  other('other', 'Lainnya');

  const ReportReason(this.wire, this.label);
  final String wire;
  final String label;
}

abstract interface class ComposeApi {
  Future<ComposeResponse> compose(ComposeRequest req);

  /// Buat [clientReportId] sekali per laporan dan gunakan kembali ketika mengirim ulang.
  Future<String> report({
    required String clientReportId,
    required String outputRef,
    required String outputKind,
    required ReportReason reason,
    String? excerpt,
  });
}

class HttpComposeApi implements ComposeApi {
  HttpComposeApi({
    required this.baseUrl,
    required this.installId,
    this.appKey = '',
    http.Client? client,
    DateTime Function()? clock,
  })  : _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  final String baseUrl;
  final String installId;
  final String appKey;
  final http.Client _client;
  final DateTime Function() _clock;
  static const timeout = Duration(seconds: 30);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'X-Install-Id': installId,
        if (appKey.isNotEmpty) 'X-Tampt-Key': appKey,
      };

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final http.Response res;
    try {
      res = await _client
          .post(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException(ApiFailureKind.timeout, 'CLIENT_TIMEOUT', 'Server terlalu lama merespons.');
    } on SocketException {
      throw const ApiException(ApiFailureKind.offline, 'OFFLINE', 'Tidak ada koneksi ke server.');
    } on http.ClientException {
      throw const ApiException(ApiFailureKind.offline, 'OFFLINE', 'Tidak ada koneksi ke server.');
    }
    if (res.statusCode == 413) {
      throw const ApiException(ApiFailureKind.invalid, 'PAYLOAD_TOO_LARGE', 'Ukuran permintaan melebihi batas.');
    }
    try {
      final data = (jsonDecode(utf8.decode(res.bodyBytes)) as Map).cast<String, dynamic>();
      if (res.statusCode >= 200 && res.statusCode < 300) return data;
      final err = (data['error'] as Map?)?.cast<String, dynamic>() ?? const {};
      final code = err['code'] as String? ?? 'HTTP_${res.statusCode}';
      final msg = err['message'] as String? ?? 'Terjadi kesalahan.';
      throw ApiException(
        _kindFor(code, res.statusCode),
        code,
        msg,
        retryAfter: _parseRetryAfter(res.headers['retry-after'], _clock),
      );
    } on FormatException {
      if (res.statusCode == 504) {
        throw const ApiException(ApiFailureKind.timeout, 'MODEL_TIMEOUT', 'Model terlalu lama merespons. Coba lagi.');
      }
      if (res.statusCode == 502 || res.statusCode == 503) {
        throw ApiException(ApiFailureKind.model, 'HTTP_${res.statusCode}', 'Layanan sedang bermasalah. Coba lagi.');
      }
      throw ApiException.badResponse;
    } on TypeError {
      throw ApiException.badResponse;
    }
  }

  static Duration? _parseRetryAfter(String? raw, DateTime Function() clock) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final seconds = int.tryParse(trimmed);
    if (seconds != null) return seconds > 0 ? Duration(seconds: seconds) : null;
    try {
      final diff = HttpDate.parse(trimmed).difference(clock().toUtc());
      return diff > Duration.zero ? diff : null;
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    }
  }

  static ApiFailureKind _kindFor(String code, int status) => switch (code) {
        'RATE_LIMITED' => ApiFailureKind.quota,
        'CONTENT_BLOCKED' => ApiFailureKind.blocked,
        'APP_CHECK_REQUIRED' => ApiFailureKind.access,
        'INVALID_INPUT' || 'PAYLOAD_TOO_LARGE' => ApiFailureKind.invalid,
        'MODEL_TIMEOUT' => ApiFailureKind.timeout,
        'GENERATION_DISABLED' => ApiFailureKind.disabled,
        _ => ApiFailureKind.model,
      };

  @override
  Future<ComposeResponse> compose(ComposeRequest req) async =>
      ComposeResponse.fromJson(await _post('/v1/compose', req.toJson()));

  @override
  Future<String> report({
    required String clientReportId,
    required String outputRef,
    required String outputKind,
    required ReportReason reason,
    String? excerpt,
  }) async {
    final data = await _post('/v1/reports', {
      'schemaVersion': 1,
      'clientReportId': clientReportId,
      'outputRef': outputRef,
      'outputKind': outputKind,
      'reason': reason.wire,
      'excerpt': ?excerpt,
    });
    final version = data['schemaVersion'];
    final reportId = data['reportId'];
    if (version is! int || version != 1 || reportId is! String || reportId.trim().isEmpty) {
      throw ApiException.badResponse;
    }
    return reportId;
  }
}
