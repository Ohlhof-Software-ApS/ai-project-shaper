//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/project_planning/open_ai/base_request_payload.dart

/// Base interface for request payloads sent to OpenAI endpoints.
/// Text JSON responses and image generations share this abstraction.
abstract class BaseRequestPayload {
  /// Endpoint URL to post to (e.g., responses or images/generations)
  String get endpointUrl;

  /// Serialize body to JSON
  Map<String, dynamic> toJson();
}
