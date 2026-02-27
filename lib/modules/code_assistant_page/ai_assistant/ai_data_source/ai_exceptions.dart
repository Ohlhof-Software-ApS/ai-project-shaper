enum AiFailureCategory {
  httpFailure,
  parseFailure,
  networkFailure,
  unknownFailure,
}

class AiApiException implements Exception {
  final int statusCode;
  final String message;
  final String? rawResponse;

  /// High-level failure category used by retry/orchestration logic.
  final AiFailureCategory failureCategory;

  /// Whether retry orchestration is allowed to retry this failure.
  final bool retryable;

  /// Optional phase marker (request_start, poll, response_parse, download, ...).
  final String phase;

  /// Optional machine-readable code used for badges/logging.
  final String? detailsCode;

  AiApiException(
    this.statusCode,
    this.message, {
    this.rawResponse,
    this.failureCategory = AiFailureCategory.unknownFailure,
    this.retryable = false,
    this.phase = 'request',
    this.detailsCode,
  });

  @override
  String toString() {
    final code = (detailsCode ?? '').trim();
    final status = statusCode > 0 ? 'HTTP $statusCode' : 'NO_HTTP_STATUS';
    final codePart = code.isEmpty ? '' : ' [$code]';
    return 'AiApiException($status$codePart, phase=$phase, retryable=$retryable): $message';
  }
}

class UnauthorizedException extends AiApiException {
  UnauthorizedException(
    String message, {
    String? rawResponse,
    String phase = 'request',
    String? detailsCode,
  }) : super(
          401,
          message,
          rawResponse: rawResponse,
          failureCategory: AiFailureCategory.httpFailure,
          retryable: false,
          phase: phase,
          detailsCode: detailsCode ?? 'HTTP_401_UNAUTHORIZED',
        );
}

class RateLimitException extends AiApiException {
  RateLimitException(
    String message, {
    String? rawResponse,
    String phase = 'request',
    String? detailsCode,
  }) : super(
          429,
          message,
          rawResponse: rawResponse,
          failureCategory: AiFailureCategory.httpFailure,
          retryable: true,
          phase: phase,
          detailsCode: detailsCode ?? 'HTTP_429_RATE_LIMIT',
        );
}

class BadRequestException extends AiApiException {
  BadRequestException(
    String message, {
    String? rawResponse,
    String phase = 'request',
    String? detailsCode,
  }) : super(
          400,
          message,
          rawResponse: rawResponse,
          failureCategory: AiFailureCategory.httpFailure,
          retryable: false,
          phase: phase,
          detailsCode: detailsCode ?? 'HTTP_400_BAD_REQUEST',
        );
}

class NetworkException extends AiApiException {
  NetworkException(
    String message, {
    int statusCode = 0,
    String? rawResponse,
    bool retryable = true,
    String phase = 'request',
    String? detailsCode,
  }) : super(
          statusCode,
          message,
          rawResponse: rawResponse,
          failureCategory: AiFailureCategory.networkFailure,
          retryable: retryable,
          phase: phase,
          detailsCode: detailsCode ?? 'NETWORK_FAILURE',
        );
}

class ResponseParseException extends AiApiException {
  ResponseParseException(
    String message, {
    int statusCode = 200,
    String? rawResponse,
    bool retryable = true,
    String phase = 'response_parse',
    String? detailsCode,
  }) : super(
          statusCode,
          message,
          rawResponse: rawResponse,
          failureCategory: AiFailureCategory.parseFailure,
          retryable: retryable,
          phase: phase,
          detailsCode: detailsCode ?? 'RESPONSE_PARSE_FAILURE',
        );
}

class UnexpectedResponseException extends AiApiException {
  UnexpectedResponseException(
    int statusCode,
    String message, {
    String? rawResponse,
    AiFailureCategory? failureCategory,
    bool? retryable,
    String phase = 'request',
    String? detailsCode,
  }) : super(
          statusCode,
          message,
          rawResponse: rawResponse,
          failureCategory: failureCategory ??
              (statusCode >= 400 ? AiFailureCategory.httpFailure : AiFailureCategory.unknownFailure),
          retryable: retryable ?? (statusCode >= 500 || statusCode == 408 || statusCode == 429),
          phase: phase,
          detailsCode:
              detailsCode ?? (statusCode > 0 ? 'HTTP_${statusCode}_UNEXPECTED' : 'UNEXPECTED_RESPONSE'),
        );
}
