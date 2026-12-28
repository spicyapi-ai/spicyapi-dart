# spicyapi

Pure Dart client for [SpicyAPI](https://spicyapi.ai) — a single API for image,
video, audio, and chat models with upfront USD quoting and asynchronous task
execution.

- Platform: <https://spicyapi.ai>
- Documentation: <https://docs.spicyapi.ai>
- Support: `support@spicyapi.ai`

Because this package depends only on `package:http` and uses zero `dart:io`
imports, it runs identically across Android, iOS, Linux, macOS, Web, and
Windows.

> **Security note:** Keep `SPICY_API_KEY` on your server or trusted backend
> rather than embedding long-lived keys inside client-distributed apps.

## Installation

```bash
dart pub add spicyapi
```

## Quick Start

```dart
import 'package:spicyapi/spicyapi.dart';

Future<void> main() async {
  final client = SpicyClient(apiKey: 'sk-spicy-...');

  try {
    // 1. Browse the public model catalog (works without an API key too)
    final catalog = await client.listModels(locale: 'en');
    print('Models available: ${catalog.items.length}');

    // 2. Get an exact USD quote before holding funds
    final quote = await client.quote(
      const QuoteRequest(
        model: 'bytedance/seedream-5.5/edit',
        input: <String, dynamic>{
          'prompt': 'Minimalist ceramic lamp on a limestone counter',
        },
      ),
    );

    // 3. Submit a task pinned to the quote with an idempotency key
    final created = await client.createTask(
      CreateTaskRequest(
        model: quote.model,
        input: const <String, dynamic>{
          'prompt': 'Minimalist ceramic lamp on a limestone counter',
        },
        quoteId: quote.quoteId,
        expectedCost: quote.estimatedCost,
      ),
      options: const CreateTaskOptions(
        idempotencyKey: 'lamp-render-001',
        waitSeconds: 15,
      ),
    );

    // 4. Fetch the task status and output assets
    final record = await client.getTask(created.taskId);
    print('Task ${record.taskId}: ${record.state.name}');

    // 5. Call OpenAI-compatible chat completions
    final chat = await client.chatCompletions(
      const ChatCompletionRequest(
        model: 'deepseek/deepseek-v3/chat',
        messages: <ChatMessage>[
          ChatMessage.user('Summarize SpicyAPI task states in one sentence.'),
        ],
      ),
    );
    print(chat.choices.first.message.content);
  } finally {
    client.close();
  }
}
```

## Endpoints Covered

| Method | Route | Auth |
| --- | --- | --- |
| `listModels` | `GET /console/v1/catalog/models` | Public |
| `quote` | `POST /api/v1/jobs/quote` | Bearer |
| `createTask` | `POST /api/v1/jobs/createTask` | Bearer |
| `getTask` | `GET /api/v1/jobs/recordInfo` | Bearer |
| `chatCompletions` | `POST /v1/chat/completions` | Bearer |

## Verification

```bash
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart pub publish --dry-run
```

## License

MIT — see [LICENSE](LICENSE).
