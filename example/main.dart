import 'package:spicyapi/spicyapi.dart';

/// Demonstrates public catalog discovery, USD quoting, task submission,
/// polling, and chat completions with [SpicyClient].
Future<void> main() async {
  // Pass your key at compile time via `--dart-define=SPICY_API_KEY=sk-spicy-...`
  // or inject it from your backend secret store.
  const apiKey = String.fromEnvironment('SPICY_API_KEY');
  final client = SpicyClient(apiKey: apiKey.isEmpty ? null : apiKey);

  try {
    final catalog = await client.listModels(locale: 'en');
    print('Loaded ${catalog.items.length} public SpicyAPI models.');

    if (apiKey.isEmpty) {
      print('Set SPICY_API_KEY to run authenticated quote and task requests.');
      return;
    }

    final quote = await client.quote(
      const QuoteRequest(
        model: 'bytedance/seedream-5.5/edit',
        input: <String, dynamic>{
          'prompt': 'Minimalist ceramic lamp on a limestone counter',
        },
      ),
    );
    print('Quote ${quote.quoteId}: ${quote.estimatedCost} ${quote.currency}');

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
        idempotencyKey: 'example-ceramic-lamp-001',
        waitSeconds: 15,
      ),
    );

    final record = await client.getTask(created.taskId);
    print('Task ${record.taskId} state: ${record.state.name}');

    final chat = await client.chatCompletions(
      const ChatCompletionRequest(
        model: 'deepseek/deepseek-v3/chat',
        messages: <ChatMessage>[
          ChatMessage.user('Explain pay-as-you-go API quoting in one line.'),
        ],
      ),
    );
    if (chat.choices.isNotEmpty) {
      print(chat.choices.first.message.content);
    }
  } finally {
    client.close();
  }
}
