class AiApiException implements Exception {
  final int statusCode;
  final String message;
  AiApiException(this.statusCode, this.message);

  @override
  String toString() => 'AiApiException($statusCode): $message';
}

class UnauthorizedException extends AiApiException {
  UnauthorizedException(String message) : super(401, message);
}

class RateLimitException extends AiApiException {
  RateLimitException(String message) : super(429, message);
}

class BadRequestException extends AiApiException {
  BadRequestException(String message) : super(400, message);
}

class UnexpectedResponseException extends AiApiException {
  UnexpectedResponseException(int statusCode, String message)
      : super(statusCode, message);
}
//TODO Update AiApiException to include a `final String? rawResponse;` field. Update GeminiApiClient and OpenAiDataSource to pass `res.body` to the exception constructor.
