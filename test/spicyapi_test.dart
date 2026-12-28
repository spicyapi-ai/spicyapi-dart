import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:spicyapi/spicyapi.dart';
import 'package:test/test.dart';

void main() {
  group('SpicyClient', () {
    test('listModels reads public catalog without an API key', () async {
      late http.Request captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 200,
            'msg': 'success',
            'request_id': 'req_cat_1',
            'data': <String, dynamic>{
              'locale': 'en',
              'items': <Map<String, dynamic>>[
                <String, dynamic>{
                  'model': 'bytedance/seedream-5.5/edit',
                  'slug': 'bytedance/seedream-5.5/edit',
                  'displayName': 'Seedream 5.5',
                  'provider': 'ByteDance',
                  'modality': 'image',
                  'tasks': <String>['image-to-image'],
                  'callable': true,
                  'status': 'live',
                  'price': <String, dynamic>{
                    'amount': '0.04',
                    'currency': 'USD',
                    'unit': 'image',
                  },
                },
              ],
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final client = SpicyClient(httpClient: mockClient);
      final catalog = await client.listModels(locale: 'en');

      expect(captured.method, equals('GET'));
      expect(
        captured.url.toString(),
        equals('https://api.spicyapi.ai/console/v1/catalog/models?locale=en'),
      );
      expect(captured.headers.containsKey('Authorization'), isFalse);
      expect(catalog.locale, equals('en'));
      expect(catalog.items, hasLength(1));
      expect(catalog.items.first.model, equals('bytedance/seedream-5.5/edit'));
      expect(catalog.items.first.price?.currency, equals('USD'));
    });

    test('quote posts payload with Bearer auth and parses USD quote', () async {
      late http.Request captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 200,
            'msg': 'success',
            'request_id': 'req_quote_1',
            'data': <String, dynamic>{
              'quoteId': 'qt_1234',
              'model': 'bytedance/seedream-5.5/edit',
              'estimatedCost': '0.0400',
              'maxCharge': '0.0400',
              'currency': 'USD',
              'quantity': '1',
              'unit': 'image',
              'expiresAt': '2026-12-28T05:00:00Z',
            },
          }),
          200,
        );
      });

      final client = SpicyClient(
        apiKey: 'sk-spicy-test',
        httpClient: mockClient,
      );
      final quote = await client.quote(
        const QuoteRequest(
          model: 'bytedance/seedream-5.5/edit',
          input: <String, dynamic>{'prompt': 'Oak studio chair'},
        ),
      );

      expect(captured.method, equals('POST'));
      expect(
        captured.url.toString(),
        equals('https://api.spicyapi.ai/api/v1/jobs/quote'),
      );
      expect(captured.headers['Authorization'], equals('Bearer sk-spicy-test'));
      expect(quote.quoteId, equals('qt_1234'));
      expect(quote.estimatedCost, equals('0.0400'));
      expect(quote.currency, equals('USD'));
    });

    test('createTask forwards idempotency, retention, and wait query',
        () async {
      late http.Request captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 200,
            'msg': 'success',
            'request_id': 'req_create_1',
            'data': <String, dynamic>{
              'taskId': 'tsk_777',
              'state': 'queued',
              'estimatedCost': '0.0400',
              'deadlineAt': '2026-12-28T05:10:00Z',
            },
          }),
          200,
        );
      });

      final client = SpicyClient(
        apiKey: 'sk-spicy-test',
        httpClient: mockClient,
      );
      final created = await client.createTask(
        const CreateTaskRequest(
          model: 'bytedance/seedream-5.5/edit',
          input: <String, dynamic>{'prompt': 'Timber pavilion sketch'},
          quoteId: 'qt_1234',
          expectedCost: '0.0400',
        ),
        options: const CreateTaskOptions(
          idempotencyKey: 'idem-99',
          waitSeconds: 20,
          retentionSeconds: 1800,
        ),
      );

      expect(captured.method, equals('POST'));
      expect(
        captured.url.toString(),
        equals('https://api.spicyapi.ai/api/v1/jobs/createTask?wait=20'),
      );
      expect(captured.headers['Idempotency-Key'], equals('idem-99'));
      expect(captured.headers['X-Spicy-Retention'], equals('1800'));
      expect(created.taskId, equals('tsk_777'));
      expect(created.state, equals(TaskState.queued));
      expect(created.state.isTerminal, isFalse);
    });

    test('getTask parses terminal state and output assets', () async {
      late http.Request captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 200,
            'msg': 'success',
            'request_id': 'req_rec_1',
            'data': <String, dynamic>{
              'taskId': 'tsk_777',
              'model': 'bytedance/seedream-5.5/edit',
              'state': 'succeeded',
              'cost': '0.0400',
              'settled': true,
              'createdAt': '2026-12-28T05:00:00Z',
              'completedAt': '2026-12-28T05:00:09Z',
              'output': <String, dynamic>{
                'assets': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'key': 'outputs/tsk_777/0.png',
                    'url': 'https://cdn.spicyapi.ai/signed/0.png',
                    'mimeType': 'image/png',
                  },
                ],
              },
            },
          }),
          200,
        );
      });

      final client = SpicyClient(
        apiKey: 'sk-spicy-test',
        httpClient: mockClient,
      );
      final record = await client.getTask('tsk_777');

      expect(captured.method, equals('GET'));
      expect(
        captured.url.toString(),
        equals('https://api.spicyapi.ai/api/v1/jobs/recordInfo?taskId=tsk_777'),
      );
      expect(record.isTerminal, isTrue);
      expect(record.settled, isTrue);
      expect(record.output?.assets, hasLength(1));
      expect(record.output?.assets.first.mimeType, equals('image/png'));
    });

    test('chatCompletions parses OpenAI response and task header', () async {
      late http.Request captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'id': 'chatcmpl_456',
            'object': 'chat.completion',
            'created': 1766890000,
            'model': 'deepseek/deepseek-v3/chat',
            'choices': <Map<String, dynamic>>[
              <String, dynamic>{
                'index': 0,
                'message': <String, dynamic>{
                  'role': 'assistant',
                  'content': 'Hello from SpicyAPI.',
                },
                'finish_reason': 'stop',
              },
            ],
            'usage': <String, dynamic>{
              'prompt_tokens': 8,
              'completion_tokens': 4,
              'total_tokens': 12,
            },
          }),
          200,
          headers: <String, String>{
            'content-type': 'application/json',
            'x-spicy-task-id': 'tsk_chat_10',
          },
        );
      });

      final client = SpicyClient(
        apiKey: 'sk-spicy-test',
        httpClient: mockClient,
      );
      final response = await client.chatCompletions(
        const ChatCompletionRequest(
          model: 'deepseek/deepseek-v3/chat',
          messages: <ChatMessage>[ChatMessage.user('Hi')],
          temperature: 0.2,
        ),
        idempotencyKey: 'chat-idem-1',
      );

      expect(captured.method, equals('POST'));
      expect(
        captured.url.toString(),
        equals('https://api.spicyapi.ai/v1/chat/completions'),
      );
      expect(captured.headers['Idempotency-Key'], equals('chat-idem-1'));
      expect(response.id, equals('chatcmpl_456'));
      expect(response.taskId, equals('tsk_chat_10'));
      expect(
        response.choices.first.message.content,
        equals('Hello from SpicyAPI.'),
      );
      expect(response.usage?.totalTokens, equals(12));
    });

    test('surfaces SpicyApiException with status, code, and requestId',
        () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 40201,
            'msg': 'Insufficient balance',
            'request_id': 'req_bal_402',
          }),
          402,
        );
      });

      final client = SpicyClient(
        apiKey: 'sk-spicy-test',
        httpClient: mockClient,
      );

      await expectLater(
        () => client.quote(
          const QuoteRequest(model: 'example/model', input: <String, dynamic>{}),
        ),
        throwsA(
          isA<SpicyApiException>()
              .having((e) => e.statusCode, 'statusCode', 402)
              .having((e) => e.code, 'code', '40201')
              .having((e) => e.requestId, 'requestId', 'req_bal_402'),
        ),
      );
    });

    test('throws StateError when authenticated endpoint lacks apiKey',
        () async {
      final mockClient = MockClient((request) async {
        fail('Network should not be called without apiKey');
      });
      final client = SpicyClient(httpClient: mockClient);

      await expectLater(
        () => client.getTask('tsk_1'),
        throwsStateError,
      );
    });
  });
}
