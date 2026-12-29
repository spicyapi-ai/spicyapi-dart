import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spicyapi/spicyapi.dart';
import 'package:test/test.dart';

const _key = 'fixture-key';
const _quote = QuoteRequest(model: 'm', input: {'prompt': 'studio'});

SpicyClient _client(Future<http.Response> Function(http.Request) send) =>
    SpicyClient(apiKey: _key, httpClient: MockClient(send));

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json'});

void main() {
  test('401 keeps the status and code but scrubs echoed credentials', () async {
    final client = _client((_) async => _json(401, {
          'code': 40101,
          'msg': 'Invalid Bearer $_key',
          'request_id': 'req-$_key',
        }));
    await expectLater(
      client.quote(_quote),
      throwsA(isA<SpicyApiException>()
          .having((e) => e.statusCode, 'status', 401)
          .having((e) => e.code, 'code', '40101')
          .having((e) => e.message, 'message', contains('Invalid'))
          .having((e) => e.toString(), 'diagnostics', isNot(contains(_key)))),
    );
  });

  test('503 chat response falls back to the error type', () async {
    final client = _client((_) async => _json(503, {
          'error': {'message': 'Busy $_key', 'type': 'unavailable'},
          'request_id': 'r-5',
        }));
    await expectLater(
      client.chatCompletions(
        const ChatCompletionRequest(
            model: 'm', messages: [ChatMessage.user('hi')]),
      ),
      throwsA(isA<SpicyApiException>()
          .having((e) => e.statusCode, 'status', 503)
          .having((e) => e.code, 'code', 'unavailable')
          .having((e) => e.requestId, 'request ID', 'r-5')
          .having((e) => e.toString(), 'diagnostics', isNot(contains(_key)))),
    );
  });

  test('plain-text gateway errors are safe to log', () async {
    final client =
        _client((_) async => http.Response('Bad gateway $_key', 502));
    await expectLater(
      client.getTask('t'),
      throwsA(isA<SpicyApiException>()
          .having((e) => e.statusCode, 'status', 502)
          .having((e) => e.message, 'message', isNot(contains(_key)))),
    );
  });

  test('price change inside HTTP 200 is a business error', () async {
    final client = _client((_) async => _json(200, {
          'code': 40901,
          'msg': 'Price changed',
          'request_id': 'req-2',
          'data': {'reason': 'refresh_quote'},
        }));
    await expectLater(
      client.createTask(const CreateTaskRequest(model: 'm', input: {})),
      throwsA(isA<SpicyApiException>()
          .having((e) => e.statusCode, 'status', 200)
          .having((e) => e.code, 'code', '40901')
          .having((e) => e.requestId, 'request ID', 'req-2')),
    );
  });

  test('request timeout completes without waiting for the transport', () async {
    final pending = Completer<http.Response>();
    final client = SpicyClient(
      apiKey: _key,
      timeout: const Duration(milliseconds: 25),
      httpClient: MockClient((_) => pending.future),
    );
    await expectLater(client.getTask('t'), throwsA(isA<TimeoutException>()));
    pending.complete(http.Response('{}', 200));
  });

  test('client exceptions never echo the configured key', () async {
    final client =
        _client((_) async => throw http.ClientException('Bad $_key'));
    await expectLater(
      client.listModels(),
      throwsA(isA<http.ClientException>()
          .having((e) => e.toString(), 'diagnostics', isNot(contains(_key)))),
    );
  });

  test('invalid expected costs and blank quote IDs fail before HTTP', () async {
    final client = _client((_) async => fail('Unexpected HTTP request'));
    for (final cost in [
      '',
      '1e-9',
      'NaN',
      '-1',
      '+1',
      '1.',
      '.1',
      '1\n',
      '0.0000000001'
    ]) {
      await expectLater(
        client.createTask(
            CreateTaskRequest(model: 'm', input: const {}, expectedCost: cost)),
        throwsArgumentError,
      );
    }
    await expectLater(
      client.createTask(
          const CreateTaskRequest(model: 'm', input: {}, quoteId: ' ')),
      throwsArgumentError,
    );
  });

  test('a nine-place USD amount and zero controls survive submission',
      () async {
    final client = _client((request) async {
      expect(jsonDecode(request.body)['expectedCost'], '0.000000001');
      expect(request.url.queryParameters['wait'], '0');
      expect(request.headers['X-Spicy-Retention'], '0');
      return _json(202, {
        'code': 200,
        'data': {
          'taskId': 't',
          'state': 'queued',
          'estimatedCost': '0.000000001',
          'deadlineAt': 'later',
        },
      });
    });
    final task = await client.createTask(
      const CreateTaskRequest(
          model: 'm', input: {}, quoteId: 'q', expectedCost: '0.000000001'),
      options: const CreateTaskOptions(waitSeconds: 0, retentionSeconds: 0),
    );
    expect(task.state.isTerminal, isFalse);
  });

  test('quotes reject unexpected currency and malformed USD values', () async {
    for (final bad in <Map<String, dynamic>>[
      {'currency': 'EUR'},
      {'estimatedCost': 0.1},
      {'maxCharge': '-1'},
      {'expectedCharge': '1e-3'},
      {'quoteId': ' '},
    ]) {
      final client = _client((_) async => _json(200, {
            'code': 200,
            'data': {
              'quoteId': 'q',
              'currency': 'USD',
              'estimatedCost': '1',
              'maxCharge': '1',
              ...bad,
            },
          }));
      await expectLater(
          client.quote(_quote),
          throwsA(isA<SpicyApiException>()
              .having((e) => e.message, 'message', contains('USD'))));
    }
  });

  test('polling preserves the base path and encodes the entire task ID',
      () async {
    final client = SpicyClient(
      apiKey: _key,
      baseUrl: ' https://example.test/proxy/// ',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/proxy/api/v1/jobs/recordInfo');
        expect(request.url.queryParameters, {'taskId': 'a/b &+?'});
        return _json(200, {
          'code': 200,
          'data': {
            'taskId': 'a/b &+?',
            'state': 'delayed',
            'model': 'm',
            'cost': '0',
            'createdAt': 'now',
            'settled': false,
          },
        });
      }),
    );
    final record = await client.getTask(' a/b &+? ');
    expect(record.state, TaskState.unknown);
    expect(record.isTerminal, isFalse);
    expect(TaskState.canceled.isTerminal, isTrue);
    expect(TaskState.expired.isTerminal, isTrue);
  });

  test('rejects ambiguous base URLs and nonpositive timeouts', () {
    for (final url in [
      'https:/path',
      'https://$_key@example.test',
      'https://example.test/?key=$_key',
      'https://example.test/#$_key',
      'https://bad host'
    ]) {
      expect(
          () => SpicyClient(baseUrl: url),
          throwsA(isA<ArgumentError>().having(
              (e) => e.toString(), 'diagnostics', isNot(contains(_key)))));
    }
    expect(() => SpicyClient(timeout: Duration.zero), throwsArgumentError);
  });
}
