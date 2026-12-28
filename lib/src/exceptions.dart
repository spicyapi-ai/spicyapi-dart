/// Exception thrown when SpicyAPI rejects a request or returns an error body.
class SpicyApiException implements Exception {
  /// Creates an exception describing a failed SpicyAPI response.
  const SpicyApiException({
    required this.statusCode,
    required this.message,
    this.code,
    this.requestId,
  });

  /// HTTP status code returned by the API.
  final int statusCode;

  /// Human-readable error message from the response.
  final String message;

  /// Optional SpicyAPI business error code or OpenAI compatibility code.
  final String? code;

  /// Optional server `request_id` for support inquiries (`support@spicyapi.ai`).
  final String? requestId;

  @override
  String toString() {
    final details = <String>['HTTP $statusCode'];
    if (code != null && code!.isNotEmpty) {
      details.add('code: $code');
    }
    if (requestId != null && requestId!.isNotEmpty) {
      details.add('requestId: $requestId');
    }
    return 'SpicyApiException(${details.join(', ')}): $message';
  }
}
