class AiApiException implements Exception {
  final int statusCode;
  final String message;
  final String? rawResponse;

  AiApiException(this.statusCode, this.message, {this.rawResponse});

  @override
  String toString() => 'AiApiException($statusCode): $message';
}

class UnauthorizedException extends AiApiException {
  UnauthorizedException(String message, {String? rawResponse}) : super(401, message, rawResponse: rawResponse);
}

class RateLimitException extends AiApiException {
  RateLimitException(String message, {String? rawResponse}) : super(429, message, rawResponse: rawResponse);
}

class BadRequestException extends AiApiException {
  BadRequestException(String message, {String? rawResponse}) : super(400, message, rawResponse: rawResponse);
}

class UnexpectedResponseException extends AiApiException {
  UnexpectedResponseException(int statusCode, String message, {String? rawResponse})
      : super(statusCode, message, rawResponse: rawResponse);
}
