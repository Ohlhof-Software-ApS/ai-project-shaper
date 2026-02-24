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
//TODO Modify `AiApiException` and its subclasses (`UnauthorizedException`, `RateLimitException`, `BadRequestException`, `UnexpectedResponseException`) to include an optional `String? rawResponse` parameter. Ensure HTTP clients pass `res.body` into these exceptions when throwing.
