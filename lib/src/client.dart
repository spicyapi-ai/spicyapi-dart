import 'dart:convert';

import 'package:http/http.dart' as http;

import 'exceptions.dart';
import 'models.dart';

/// Default production base URL for SpicyAPI.
const String defaultSpicyBaseUrl = 'https://api.spicyapi.ai';

/// Pure Dart HTTP client for [SpicyAPI](https://spicyapi.ai).
///
/// Uses `package:http` exclusively so the same code works across Android, iOS,
/// Linux, macOS, Web, and Windows.
class SpicyClient {
  /// Creates a [SpicyClient].
  ///
  /// [apiKey] is optional if you only call [listModels]; authenticated methods
  /// send it as `Authorization: Bearer <apiKey>`.
  SpicyClient({
    String? apiKey,
    String baseUrl = defaultSpicyBaseUrl,
    http.Client? httpClient,
    Duration timeout = const Duration(seconds: 30),
  })  : _apiKey = _normalizeOptional(apiKey),
        _baseUrl = _normalizeBaseUrl(baseUrl),
        _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _timeout = timeout;

  final String? _apiKey;
  final String _baseUrl;
  final http.Client _httpClient;
  final bool _ownsClient;
  final Duration _timeout;

  /// Fetches the public model catalog from `GET /console/v1/catalog/models`.
  ///
  /// Does not require an API key.
  Future<CatalogResponse> listModels({String? locale}) async {
    final query = locale != null && locale.trim().isNotEmpty
        ? <String, String>{'locale': locale.trim()}
        : null;
    final uri = _buildUri('/console/v1/catalog/models', query);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (_apiKey != null) 'Authorization': 'Bearer $_apiKey',
    };

    final response =
        await _httpClient.get(uri, headers: headers).timeout(_timeout);
    final data = _decodeEnvelope(response);
    return CatalogResponse.fromJson(data);
  }

  /// Requests an upfront USD quote via `POST /api/v1/jobs/quote`.
  Future<TaskQuote> quote(QuoteRequest request) async {
    final key = _requireApiKey();
    final uri = _buildUri('/api/v1/jobs/quote');
    final response = await _httpClient
        .post(
          uri,
          headers: <String, String>{
            'Authorization': 'Bearer $key',
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(request.toJson()),
        )
        .timeout(_timeout);
    final data = _decodeEnvelope(response);
    return TaskQuote.fromJson(data);
  }

  /// Submits an asynchronous generation task via `POST /api/v1/jobs/createTask`.
  Future<CreateTaskResponse> createTask(
    CreateTaskRequest request, {
    CreateTaskOptions? options,
  }) async {
    final key = _requireApiKey();
    final waitSeconds = options?.waitSeconds;
    if (waitSeconds != null && waitSeconds < 0) {
      throw ArgumentError.value(
        waitSeconds,
        'options.waitSeconds',
        'must not be negative',
      );
    }
    final retentionSeconds = options?.retentionSeconds;
    if (retentionSeconds != null && retentionSeconds < 0) {
      throw ArgumentError.value(
        retentionSeconds,
        'options.retentionSeconds',
        'must not be negative',
      );
    }

    final query = waitSeconds != null
        ? <String, String>{'wait': waitSeconds.toString()}
        : null;
    final uri = _buildUri('/api/v1/jobs/createTask', query);
    final headers = <String, String>{
      'Authorization': 'Bearer $key',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    final idem = _normalizeOptional(options?.idempotencyKey);
    if (idem != null) {
      headers['Idempotency-Key'] = idem;
    }
    if (retentionSeconds != null) {
      headers['X-Spicy-Retention'] = retentionSeconds.toString();
    }

    var effectiveTimeout = _timeout;
    if (waitSeconds != null) {
      final waitBudget = Duration(seconds: waitSeconds + 10);
      if (waitBudget > effectiveTimeout) {
        effectiveTimeout = waitBudget;
      }
    }

    final response = await _httpClient
        .post(uri, headers: headers, body: jsonEncode(request.toJson()))
        .timeout(effectiveTimeout);
    final data = _decodeEnvelope(response);
    return CreateTaskResponse.fromJson(data);
  }

  /// Fetches a task status record via `GET /api/v1/jobs/recordInfo`.
  Future<TaskRecord> getTask(String taskId) async {
    final key = _requireApiKey();
    final trimmed = taskId.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(taskId, 'taskId', 'must not be empty');
    }

    final uri = _buildUri(
      '/api/v1/jobs/recordInfo',
      <String, String>{'taskId': trimmed},
    );
    final response = await _httpClient
        .get(
          uri,
          headers: <String, String>{
            'Authorization': 'Bearer $key',
            'Accept': 'application/json',
          },
        )
        .timeout(_timeout);
    final data = _decodeEnvelope(response);
    return TaskRecord.fromJson(data);
  }

  /// Calls the OpenAI-compatible endpoint at `POST /v1/chat/completions`.
  Future<ChatCompletionResponse> chatCompletions(
    ChatCompletionRequest request, {
    String? idempotencyKey,
  }) async {
    final key = _requireApiKey();
    final uri = _buildUri('/v1/chat/completions');
    final headers = <String, String>{
      'Authorization': 'Bearer $key',
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    final idem = _normalizeOptional(idempotencyKey);
    if (idem != null) {
      headers['Idempotency-Key'] = idem;
    }

    final response = await _httpClient
        .post(uri, headers: headers, body: jsonEncode(request.toJson()))
        .timeout(_timeout);

    final bodyText = response.body.trim();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _parseChatError(response.statusCode, bodyText);
    }

    final decoded = _decodeJsonMap(response.statusCode, bodyText);
    if (decoded.containsKey('error')) {
      throw _parseChatError(response.statusCode, bodyText);
    }

    final taskId = response.headers['x-spicy-task-id'];
    return ChatCompletionResponse.fromJson(decoded, taskId: taskId);
  }

  /// Closes the underlying HTTP client if this instance created it.
  void close() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  String _requireApiKey() {
    final key = _apiKey;
    if (key == null || key.isEmpty) {
      throw StateError(
        'An API key is required for this endpoint. '
        'Pass apiKey to SpicyClient(...).',
      );
    }
    return key;
  }

  Uri _buildUri(String path, [Map<String, String>? queryParameters]) {
    final base = Uri.parse('$_baseUrl$path');
    if (queryParameters == null || queryParameters.isEmpty) {
      return base;
    }
    return base.replace(queryParameters: queryParameters);
  }

  Map<String, dynamic> _decodeEnvelope(http.Response response) {
    final status = response.statusCode;
    final bodyText = response.body.trim();
    Map<String, dynamic>? envelope;
    if (bodyText.isNotEmpty) {
      try {
        final parsed = jsonDecode(bodyText);
        if (parsed is Map<String, dynamic>) {
          envelope = parsed;
        }
      } on FormatException {
        envelope = null;
      }
    }

    if (status < 200 || status >= 300) {
      if (envelope != null) {
        final msg = (envelope['msg'] as String?)?.trim();
        throw SpicyApiException(
          statusCode: status,
          code: envelope['code']?.toString(),
          message: (msg != null && msg.isNotEmpty)
              ? msg
              : 'Request failed with HTTP $status',
          requestId: envelope['request_id'] as String?,
        );
      }
      throw SpicyApiException(
        statusCode: status,
        message: bodyText.isNotEmpty
            ? bodyText
            : 'Request failed with HTTP $status',
      );
    }

    if (envelope == null) {
      throw SpicyApiException(
        statusCode: status,
        message: 'Expected a JSON object envelope from SpicyAPI',
      );
    }

    final envelopeCode = envelope['code'];
    if (envelopeCode != 200) {
      final msg = (envelope['msg'] as String?)?.trim();
      throw SpicyApiException(
        statusCode: status,
        code: envelopeCode?.toString(),
        message: (msg != null && msg.isNotEmpty)
            ? msg
            : 'Unexpected API envelope code $envelopeCode',
        requestId: envelope['request_id'] as String?,
      );
    }

    final data = envelope['data'];
    if (data is! Map<String, dynamic>) {
      throw SpicyApiException(
        statusCode: status,
        message: 'Response envelope succeeded without a JSON data object',
        requestId: envelope['request_id'] as String?,
      );
    }
    return data;
  }

  Map<String, dynamic> _decodeJsonMap(int statusCode, String bodyText) {
    try {
      final parsed = jsonDecode(bodyText);
      if (parsed is Map<String, dynamic>) {
        return parsed;
      }
    } on FormatException {
      // Fall through to structured exception below.
    }
    throw SpicyApiException(
      statusCode: statusCode,
      message: 'Expected a JSON object response from SpicyAPI',
    );
  }

  SpicyApiException _parseChatError(int statusCode, String bodyText) {
    if (bodyText.isNotEmpty) {
      try {
        final parsed = jsonDecode(bodyText);
        if (parsed is Map<String, dynamic>) {
          final errorObj = parsed['error'];
          if (errorObj is Map<String, dynamic>) {
            final msg = (errorObj['message'] as String?)?.trim();
            final code =
                errorObj['code']?.toString() ?? errorObj['type']?.toString();
            return SpicyApiException(
              statusCode: statusCode,
              code: code,
              message: (msg != null && msg.isNotEmpty)
                  ? msg
                  : 'Chat completion failed with HTTP $statusCode',
              requestId: parsed['request_id'] as String?,
            );
          }
        }
      } on FormatException {
        // Ignore and fall back to raw text.
      }
    }
    return SpicyApiException(
      statusCode: statusCode,
      message: bodyText.isNotEmpty
          ? bodyText
          : 'Chat completion failed with HTTP $statusCode',
    );
  }

  static String? _normalizeOptional(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  static String _normalizeBaseUrl(String value) {
    final trimmed = value.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw ArgumentError.value(
        value,
        'baseUrl',
        'must be an absolute http:// or https:// URL',
      );
    }
    return trimmed;
  }
}
