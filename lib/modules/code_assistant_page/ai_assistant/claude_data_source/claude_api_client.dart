import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';

class ClaudeApiClient {
  final String apiKey;
  final http.Client _http;
  final String baseUrl;
  final Duration requestTimeout;

  ClaudeApiClient({
    required this.apiKey,
    http.Client? httpClient,
    this.baseUrl = 'https://api.anthropic.com/v1',
    this.requestTimeout = const Duration(minutes: 60),
  }) : _http = (httpClient ?? http.Client());

  Future<Map<String, dynamic>> createMessage({
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('$baseUrl/messages');

    http.Response res;
    try {
      final headers = <String, String>{
        'x-api-key': apiKey,
        'anthropic-version': '2023-06-01',
        'content-type': 'application/json',
      };

      res = await _http.post(uri, headers: headers, body: jsonEncode(payload)).timeout(requestTimeout);
    } on TimeoutException {
      throw NetworkException(
        'Request timeout contacting Claude. Please try again.',
        statusCode: 408,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'CLAUDE_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error contacting Claude: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'CLAUDE_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error contacting Claude: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'CLAUDE_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: 'request');

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (e) {
      throw ResponseParseException(
        'Invalid JSON response from Claude',
        statusCode: res.statusCode,
        rawResponse: res.body,
        retryable: true,
        phase: 'response_parse',
        detailsCode: 'CLAUDE_INVALID_JSON_RESPONSE',
      );
    }
  }

  void _throwOnHttpError(int statusCode, String body, {required String phase}) {
    final msg = _safeError(body);

    if (statusCode == 401 || statusCode == 403) {
      throw UnauthorizedException(msg, rawResponse: body, phase: phase, detailsCode: 'CLAUDE_UNAUTHORIZED');
    }
    if (statusCode == 429) {
      throw RateLimitException(msg, rawResponse: body, phase: phase, detailsCode: 'CLAUDE_RATE_LIMIT');
    }
    if (statusCode == 400) {
      throw BadRequestException(msg, rawResponse: body, phase: phase, detailsCode: 'CLAUDE_BAD_REQUEST');
    }
    if (statusCode >= 500) {
      throw UnexpectedResponseException(statusCode, msg, rawResponse: body, retryable: true, phase: phase);
    }
    if (statusCode >= 400) {
      throw UnexpectedResponseException(statusCode, msg, rawResponse: body, retryable: false, phase: phase);
    }
  }

  static Map<String, dynamic>? extractFirstJson(Map<String, dynamic> response) {
    final content = response['content'];
    if (content is! List || content.isEmpty) return null;

    for (final block in content) {
      if (block['type'] == 'text') {
        final text = (block['text'] ?? '').toString().trim();
        // Since we enforce json_schema, Claude guarantees the entire text block is JSON
        if (text.startsWith('{') && text.endsWith('}')) {
          try {
            return jsonDecode(text) as Map<String, dynamic>;
          } catch (_) {}
        }
      }
    }
    return null;
  }

  static String? extractRawText(Map<String, dynamic> response) {
    final content = response['content'];
    if (content is! List || content.isEmpty) return null;

    final sb = StringBuffer();
    for (final block in content) {
      if (block['type'] == 'text') {
        sb.write(block['text']);
      }
    }
    final text = sb.toString().trim();
    return text.isEmpty ? null : text;
  }

  String _safeError(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['error'] is Map) {
        final msg = j['error']['message']?.toString();
        if (msg != null && msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return body;
  }
}
