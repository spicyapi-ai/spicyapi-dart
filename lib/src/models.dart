/// Pricing summary attached to an entry in the public model catalog.
class ModelPrice {
  /// Creates a [ModelPrice] instance.
  const ModelPrice({
    this.amount,
    this.currency,
    this.unit,
  });

  /// Parses a [ModelPrice] from a JSON object.
  factory ModelPrice.fromJson(Map<String, dynamic> json) {
    return ModelPrice(
      amount: json['amount']?.toString(),
      currency: json['currency'] as String?,
      unit: json['unit'] as String?,
    );
  }

  /// Price amount formatted as a string (typically USD).
  final String? amount;

  /// Currency code such as `'USD'`.
  final String? currency;

  /// Billing unit such as `'image'`, `'second'`, or `'1M tokens'`.
  final String? unit;
}

/// Single model record returned by `GET /console/v1/catalog/models`.
class CatalogModel {
  /// Creates a [CatalogModel] instance.
  const CatalogModel({
    required this.model,
    this.slug,
    this.displayName,
    this.provider,
    this.modality,
    this.tasks = const <String>[],
    this.callable,
    this.status,
    this.summary,
    this.price,
  });

  /// Parses a [CatalogModel] from a JSON object.
  factory CatalogModel.fromJson(Map<String, dynamic> json) {
    final rawTasks = json['tasks'];
    final tasks = rawTasks is List
        ? rawTasks.map((item) => item.toString()).toList(growable: false)
        : const <String>[];
    final rawPrice = json['price'];
    return CatalogModel(
      model: (json['model'] ?? json['slug'] ?? '') as String,
      slug: json['slug'] as String?,
      displayName: json['displayName'] as String?,
      provider: json['provider'] as String?,
      modality: json['modality'] as String?,
      tasks: tasks,
      callable: json['callable'] as bool?,
      status: json['status'] as String?,
      summary: json['summary'] as String?,
      price: rawPrice is Map<String, dynamic>
          ? ModelPrice.fromJson(rawPrice)
          : null,
    );
  }

  /// Canonical model identifier accepted by quote and task endpoints.
  final String model;

  /// Catalog slug matching [model].
  final String? slug;

  /// Display title shown in the SpicyAPI catalog.
  final String? displayName;

  /// Upstream model provider name.
  final String? provider;

  /// Primary modality such as `'image'`, `'video'`, `'audio'`, or `'text'`.
  final String? modality;

  /// Supported task types for this model.
  final List<String> tasks;

  /// Whether the model currently accepts API submissions.
  final bool? callable;

  /// Lifecycle status such as `'live'`.
  final String? status;

  /// Short catalog summary.
  final String? summary;

  /// Optional pricing summary.
  final ModelPrice? price;
}

/// Response payload from `GET /console/v1/catalog/models`.
class CatalogResponse {
  /// Creates a [CatalogResponse] instance.
  const CatalogResponse({
    required this.items,
    this.locale,
  });

  /// Parses a [CatalogResponse] from the unwrapped envelope `data` object.
  factory CatalogResponse.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map<String, dynamic>>()
            .map(CatalogModel.fromJson)
            .toList(growable: false)
        : const <CatalogModel>[];
    return CatalogResponse(
      locale: json['locale'] as String?,
      items: items,
    );
  }

  /// Locale used to render catalog text.
  final String? locale;

  /// Models returned by the public catalog.
  final List<CatalogModel> items;
}

/// Request payload for `POST /api/v1/jobs/quote`.
class QuoteRequest {
  /// Creates a [QuoteRequest] for [model] and [input].
  const QuoteRequest({
    required this.model,
    required this.input,
    this.callBackUrl,
  });

  /// Target model identifier.
  final String model;

  /// Model-specific input parameters.
  final Map<String, dynamic> input;

  /// Optional HTTPS webhook URL.
  final String? callBackUrl;

  /// Serializes this request into JSON.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'model': model,
      'input': input,
      if (callBackUrl != null) 'callBackUrl': callBackUrl,
    };
  }
}

/// USD price quote returned by `POST /api/v1/jobs/quote`.
class TaskQuote {
  /// Creates a [TaskQuote] instance.
  const TaskQuote({
    required this.quoteId,
    required this.model,
    required this.estimatedCost,
    required this.maxCharge,
    required this.currency,
    required this.quantity,
    required this.unit,
    required this.expiresAt,
    this.expectedCharge,
  });

  /// Parses a [TaskQuote] from a JSON object.
  factory TaskQuote.fromJson(Map<String, dynamic> json) {
    return TaskQuote(
      quoteId: json['quoteId'] as String,
      model: json['model'] as String,
      estimatedCost: json['estimatedCost'] as String,
      maxCharge: json['maxCharge'] as String,
      currency: json['currency'] as String,
      quantity: json['quantity'].toString(),
      unit: json['unit'] as String,
      expiresAt: json['expiresAt'] as String,
      expectedCharge: json['expectedCharge'] as String?,
    );
  }

  /// Five-minute quote identifier that can be bound to [CreateTaskRequest].
  final String quoteId;

  /// Resolved model identifier.
  final String model;

  /// Estimated USD cost as a decimal string.
  final String estimatedCost;

  /// Maximum USD amount held at submission time.
  final String maxCharge;

  /// ISO currency code (`'USD'`).
  final String currency;

  /// Estimated billable quantity.
  final String quantity;

  /// Billing unit.
  final String unit;

  /// ISO-8601 quote expiration timestamp.
  final String expiresAt;

  /// Optional economy-route charge estimate when available.
  final String? expectedCharge;
}

/// Request payload for `POST /api/v1/jobs/createTask`.
class CreateTaskRequest {
  /// Creates a [CreateTaskRequest] for [model] and [input].
  const CreateTaskRequest({
    required this.model,
    required this.input,
    this.callBackUrl,
    this.quoteId,
    this.expectedCost,
  });

  /// Target model identifier.
  final String model;

  /// Model-specific input parameters.
  final Map<String, dynamic> input;

  /// Optional webhook callback URL.
  final String? callBackUrl;

  /// Optional quote identifier returned by [TaskQuote].
  final String? quoteId;

  /// Optional expected USD cost matching [quoteId].
  final String? expectedCost;

  /// Serializes this request into JSON.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'model': model,
      'input': input,
      if (callBackUrl != null) 'callBackUrl': callBackUrl,
      if (quoteId != null) 'quoteId': quoteId,
      if (expectedCost != null) 'expectedCost': expectedCost,
    };
  }
}

/// Optional per-request headers and query parameters for task creation.
class CreateTaskOptions {
  /// Creates a [CreateTaskOptions] instance.
  const CreateTaskOptions({
    this.idempotencyKey,
    this.waitSeconds,
    this.retentionSeconds,
  });

  /// Value sent in the `Idempotency-Key` header for safe retries.
  final String? idempotencyKey;

  /// Optional server-side long-poll duration sent as `?wait=N`.
  final int? waitSeconds;

  /// Optional content retention duration in seconds (`X-Spicy-Retention`).
  final int? retentionSeconds;
}

/// Lifecycle state of an asynchronous SpicyAPI task.
enum TaskState {
  /// Accepted and queued for worker capacity.
  queued,

  /// Actively executing on an inference worker.
  running,

  /// Finished successfully with outputs available.
  succeeded,

  /// Execution failed.
  failed,

  /// Task was canceled before completion.
  canceled,

  /// Task expired before completion.
  expired,

  /// Forward-compatible fallback for unrecognized state strings.
  unknown;

  /// Parses a wire-format state string into a [TaskState].
  static TaskState parse(String? value) {
    switch (value) {
      case 'queued':
        return TaskState.queued;
      case 'running':
        return TaskState.running;
      case 'succeeded':
        return TaskState.succeeded;
      case 'failed':
        return TaskState.failed;
      case 'canceled':
        return TaskState.canceled;
      case 'expired':
        return TaskState.expired;
      default:
        return TaskState.unknown;
    }
  }

  /// Whether this state is terminal and will not change further.
  bool get isTerminal =>
      this == TaskState.succeeded ||
      this == TaskState.failed ||
      this == TaskState.canceled ||
      this == TaskState.expired;
}

/// Response payload returned by `POST /api/v1/jobs/createTask`.
class CreateTaskResponse {
  /// Creates a [CreateTaskResponse] instance.
  const CreateTaskResponse({
    required this.taskId,
    required this.state,
    required this.estimatedCost,
    required this.deadlineAt,
  });

  /// Parses a [CreateTaskResponse] from a JSON object.
  factory CreateTaskResponse.fromJson(Map<String, dynamic> json) {
    return CreateTaskResponse(
      taskId: json['taskId'] as String,
      state: TaskState.parse(json['state'] as String?),
      estimatedCost: json['estimatedCost'] as String,
      deadlineAt: json['deadlineAt'] as String,
    );
  }

  /// Identifier used to poll status via `getTask`.
  final String taskId;

  /// Current task lifecycle state.
  final TaskState state;

  /// USD amount held upon task acceptance.
  final String estimatedCost;

  /// Server execution deadline timestamp.
  final String deadlineAt;
}

/// Single output media file attached to a [TaskOutput].
class TaskOutputAsset {
  /// Creates a [TaskOutputAsset] instance.
  const TaskOutputAsset({
    this.key,
    this.url,
    this.mimeType,
    this.pending,
    this.unavailable,
  });

  /// Parses a [TaskOutputAsset] from a JSON object.
  factory TaskOutputAsset.fromJson(Map<String, dynamic> json) {
    return TaskOutputAsset(
      key: json['key'] as String?,
      url: json['url'] as String?,
      mimeType: json['mimeType'] as String?,
      pending: json['pending'] as bool?,
      unavailable: json['unavailable'] as bool?,
    );
  }

  /// Storage key within the task.
  final String? key;

  /// Signed media download URL when ready.
  final String? url;

  /// Media MIME type such as `'image/png'` or `'video/mp4'`.
  final String? mimeType;

  /// Whether the asset is still being finalized.
  final bool? pending;

  /// Whether the asset is no longer available.
  final bool? unavailable;
}

/// Structured output attached to a completed [TaskRecord].
class TaskOutput {
  /// Creates a [TaskOutput] instance.
  const TaskOutput({
    this.assets = const <TaskOutputAsset>[],
    this.text,
    this.raw = const <String, dynamic>{},
  });

  /// Parses a [TaskOutput] from a JSON object.
  factory TaskOutput.fromJson(Map<String, dynamic> json) {
    final rawAssets = json['assets'];
    final assets = rawAssets is List
        ? rawAssets
            .whereType<Map<String, dynamic>>()
            .map(TaskOutputAsset.fromJson)
            .toList(growable: false)
        : const <TaskOutputAsset>[];
    return TaskOutput(
      assets: assets,
      text: json['text'] as String?,
      raw: Map<String, dynamic>.unmodifiable(json),
    );
  }

  /// Generated media files.
  final List<TaskOutputAsset> assets;

  /// Optional plain-text result.
  final String? text;

  /// Complete unmodifiable raw JSON output map.
  final Map<String, dynamic> raw;
}

/// Full task status record returned by `GET /api/v1/jobs/recordInfo`.
class TaskRecord {
  /// Creates a [TaskRecord] instance.
  const TaskRecord({
    required this.taskId,
    required this.model,
    required this.state,
    required this.cost,
    required this.settled,
    required this.createdAt,
    this.deadlineAt,
    this.completedAt,
    this.output,
    this.errorCode,
    this.errorMessage,
  });

  /// Parses a [TaskRecord] from a JSON object.
  factory TaskRecord.fromJson(Map<String, dynamic> json) {
    final rawOutput = json['output'];
    return TaskRecord(
      taskId: json['taskId'] as String,
      model: json['model'] as String,
      state: TaskState.parse(json['state'] as String?),
      cost: json['cost'] as String,
      settled: json['settled'] as bool,
      createdAt: json['createdAt'] as String,
      deadlineAt: json['deadlineAt'] as String?,
      completedAt: json['completedAt'] as String?,
      output: rawOutput is Map<String, dynamic>
          ? TaskOutput.fromJson(rawOutput)
          : null,
      errorCode: json['errorCode'] as String?,
      errorMessage: json['errorMessage'] as String?,
    );
  }

  /// Unique task identifier.
  final String taskId;

  /// Canonical model identifier.
  final String model;

  /// Current task lifecycle state.
  final TaskState state;

  /// Held estimate while running or final USD charge once settled.
  final String cost;

  /// Whether final billing settlement has completed.
  final bool settled;

  /// ISO-8601 creation timestamp.
  final String createdAt;

  /// Optional server execution deadline timestamp.
  final String? deadlineAt;

  /// ISO-8601 completion timestamp once terminal.
  final String? completedAt;

  /// Generated outputs for succeeded tasks.
  final TaskOutput? output;

  /// Stable SpicyAPI failure identifier for failed tasks.
  final String? errorCode;

  /// Human-readable error explanation for failed tasks.
  final String? errorMessage;

  /// Whether this task has reached a terminal state.
  bool get isTerminal => state.isTerminal;
}

/// Single conversation message for `POST /v1/chat/completions`.
class ChatMessage {
  /// Creates a [ChatMessage] with [role] and [content].
  const ChatMessage({
    required this.role,
    required this.content,
  });

  /// Creates a `system` message.
  const ChatMessage.system(String this.content) : role = 'system';

  /// Creates a `user` message.
  const ChatMessage.user(String this.content) : role = 'user';

  /// Creates an `assistant` message.
  const ChatMessage.assistant(String this.content) : role = 'assistant';

  /// Message role (`'system'`, `'user'`, or `'assistant'`).
  final String role;

  /// Text string or structured multimodal content list.
  final Object content;

  /// Serializes this message to JSON.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'role': role,
      'content': content,
    };
  }
}

/// Request payload for `POST /v1/chat/completions`.
class ChatCompletionRequest {
  /// Creates a [ChatCompletionRequest] for [model] and [messages].
  const ChatCompletionRequest({
    required this.model,
    required this.messages,
    this.temperature,
    this.topP,
    this.maxTokens,
    this.seed,
    this.extra = const <String, dynamic>{},
  });

  /// Chat model identifier.
  final String model;

  /// Ordered list of chat messages.
  final List<ChatMessage> messages;

  /// Optional sampling temperature.
  final double? temperature;

  /// Optional nucleus sampling parameter.
  final double? topP;

  /// Optional maximum completion token count.
  final int? maxTokens;

  /// Optional deterministic seed.
  final int? seed;

  /// Additional model parameters merged into the JSON body.
  final Map<String, dynamic> extra;

  /// Serializes this request into JSON.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      ...extra,
      'model': model,
      'messages': messages.map((m) => m.toJson()).toList(growable: false),
      if (temperature != null) 'temperature': temperature,
      if (topP != null) 'top_p': topP,
      if (maxTokens != null) 'max_tokens': maxTokens,
      if (seed != null) 'seed': seed,
    };
  }
}

/// Assistant message returned inside a [ChatChoice].
class ChatChoiceMessage {
  /// Creates a [ChatChoiceMessage] instance.
  const ChatChoiceMessage({
    required this.role,
    this.content,
    this.reasoningContent,
  });

  /// Parses a [ChatChoiceMessage] from JSON.
  factory ChatChoiceMessage.fromJson(Map<String, dynamic> json) {
    return ChatChoiceMessage(
      role: (json['role'] ?? 'assistant') as String,
      content: json['content'] as String?,
      reasoningContent: json['reasoning_content'] as String?,
    );
  }

  /// Assistant role string.
  final String role;

  /// Generated text content.
  final String? content;

  /// Optional reasoning trace returned by reasoning models.
  final String? reasoningContent;
}

/// Single candidate choice returned by `/v1/chat/completions`.
class ChatChoice {
  /// Creates a [ChatChoice] instance.
  const ChatChoice({
    required this.index,
    required this.message,
    this.finishReason,
  });

  /// Parses a [ChatChoice] from JSON.
  factory ChatChoice.fromJson(Map<String, dynamic> json) {
    final msg = json['message'] as Map<String, dynamic>? ?? <String, dynamic>{};
    return ChatChoice(
      index: (json['index'] as num?)?.toInt() ?? 0,
      message: ChatChoiceMessage.fromJson(msg),
      finishReason: json['finish_reason'] as String?,
    );
  }

  /// Zero-based candidate index.
  final int index;

  /// Generated assistant message.
  final ChatChoiceMessage message;

  /// Stop reason such as `'stop'` or `'length'`.
  final String? finishReason;
}

/// Token usage counts returned by `/v1/chat/completions`.
class ChatUsage {
  /// Creates a [ChatUsage] instance.
  const ChatUsage({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
  });

  /// Parses a [ChatUsage] from JSON.
  factory ChatUsage.fromJson(Map<String, dynamic> json) {
    return ChatUsage(
      promptTokens: (json['prompt_tokens'] as num?)?.toInt() ?? 0,
      completionTokens: (json['completion_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
    );
  }

  /// Number of input prompt tokens.
  final int promptTokens;

  /// Number of generated completion tokens.
  final int completionTokens;

  /// Sum of prompt and completion tokens.
  final int totalTokens;
}

/// OpenAI-compatible chat completion response from `POST /v1/chat/completions`.
class ChatCompletionResponse {
  /// Creates a [ChatCompletionResponse] instance.
  const ChatCompletionResponse({
    required this.id,
    required this.model,
    required this.choices,
    this.object,
    this.created,
    this.usage,
    this.taskId,
  });

  /// Parses a [ChatCompletionResponse] from JSON and optional `X-Spicy-Task-Id`.
  factory ChatCompletionResponse.fromJson(
    Map<String, dynamic> json, {
    String? taskId,
  }) {
    final rawChoices = json['choices'];
    final choices = rawChoices is List
        ? rawChoices
            .whereType<Map<String, dynamic>>()
            .map(ChatChoice.fromJson)
            .toList(growable: false)
        : const <ChatChoice>[];
    final rawUsage = json['usage'];
    return ChatCompletionResponse(
      id: (json['id'] ?? '') as String,
      object: json['object'] as String?,
      created: (json['created'] as num?)?.toInt(),
      model: (json['model'] ?? '') as String,
      choices: choices,
      usage: rawUsage is Map<String, dynamic>
          ? ChatUsage.fromJson(rawUsage)
          : null,
      taskId: taskId,
    );
  }

  /// Completion identifier.
  final String id;

  /// Object type string (`'chat.completion'`).
  final String? object;

  /// Unix timestamp in seconds.
  final int? created;

  /// Model that served the completion.
  final String model;

  /// Returned completion choices.
  final List<ChatChoice> choices;

  /// Token usage summary when returned by the server.
  final ChatUsage? usage;

  /// SpicyAPI task identifier captured from the `X-Spicy-Task-Id` header.
  final String? taskId;
}
