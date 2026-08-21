import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';

/// Minimal Gemini API client for text (GenerateContent) and utility helpers.
class GeminiApiClient {
  final String apiKey;
  final http.Client _http;
  final String baseUrl; // e.g., https://generativelanguage.googleapis.com/v1beta

  final Duration requestTimeout;

  GeminiApiClient({
    required this.apiKey,
    http.Client? httpClient,
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    this.requestTimeout = const Duration(minutes: 30),
  }) : _http = (httpClient ?? http.Client());

  /// Calls models/{model}:generateContent with [payload].
  Future<Map<String, dynamic>> generateContent({
    required String model,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('$baseUrl/models/$model:generateContent');
    return _post(uri, payload);
  }

  Future<Map<String, dynamic>> _post(Uri uri, Map<String, dynamic> payload) async {
    http.Response res;
    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey,
      };

      final body = jsonEncode(payload);
      // await Clipboard.setData(ClipboardData(text: jsonEncode(payload)));

      res = await _http
          .post(
            uri,
            headers: headers,
            body: body,
          )
          .timeout(requestTimeout);
    } on TimeoutException {
      throw NetworkException(
        'Request timeout contacting Gemini. Please try again.',
        statusCode: 408,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'GEMINI_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error contacting Gemini: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'GEMINI_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error contacting Gemini: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'GEMINI_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: 'request');

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (e) {
      throw ResponseParseException(
        'Invalid JSON response from Gemini',
        statusCode: res.statusCode,
        rawResponse: res.body,
        retryable: true,
        phase: 'response_parse',
        detailsCode: 'GEMINI_INVALID_JSON_RESPONSE',
      );
    }
  }

  void _throwOnHttpError(int statusCode, String body, {required String phase}) {
    final msg = _safeError(body);

    if (statusCode == 401) {
      throw UnauthorizedException(
        msg,
        rawResponse: body,
        phase: phase,
        detailsCode: 'GEMINI_HTTP_401_UNAUTHORIZED',
      );
    }

    if (statusCode == 429) {
      throw RateLimitException(
        msg,
        rawResponse: body,
        phase: phase,
        detailsCode: 'GEMINI_HTTP_429_RATE_LIMIT',
      );
    }

    if (statusCode == 400) {
      throw BadRequestException(
        msg,
        rawResponse: body,
        phase: phase,
        detailsCode: 'GEMINI_HTTP_400_BAD_REQUEST',
      );
    }

    if (statusCode == 408) {
      throw UnexpectedResponseException(
        statusCode,
        msg,
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: true,
        phase: phase,
        detailsCode: 'GEMINI_HTTP_408_TIMEOUT',
      );
    }

    if (statusCode >= 500) {
      throw UnexpectedResponseException(
        statusCode,
        msg,
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: true,
        phase: phase,
        detailsCode: 'GEMINI_HTTP_${statusCode}_SERVER',
      );
    }

    if (statusCode >= 400) {
      throw UnexpectedResponseException(
        statusCode,
        msg,
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: false,
        phase: phase,
        detailsCode: 'GEMINI_HTTP_${statusCode}_CLIENT',
      );
    }
  }

  /// Extracts the first JSON object embedded in candidates[].content.parts[].text
  /// If no valid JSON object is found, returns null.
  static Map<String, dynamic>? extractFirstJson(Map<String, dynamic> response) {
    final candidates = response['candidates'];
    if (candidates is! List) return null;
    for (final c in candidates) {
      if (c is! Map) continue;
      final content = c['content'];
      if (content is! Map) continue;
      final parts = content['parts'];
      if (parts is! List) continue;
      for (final p in parts) {
        if (p is! Map) continue;
        final text = p['text'];
        if (text is! String) continue;
        final t = text.trim();
        if (t.startsWith('{') && t.endsWith('}')) {
          try {
            return jsonDecode(t) as Map<String, dynamic>;
          } catch (_) {
            // keep searching
          }
        }
      }
    }
    return null;
  }

  static String? extractRawText(Map<String, dynamic> response) {
    final candidates = response['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final c = candidates.first;
    if (c is! Map) return null;
    final content = c['content'];
    if (content is! Map) return null;
    final parts = content['parts'];
    if (parts is! List) return null;

    final sb = StringBuffer();
    for (final p in parts) {
      if (p is Map && p['text'] is String) {
        sb.write(p['text']);
      }
    }
    final text = sb.toString().trim();
    return text.isEmpty ? null : text;
  }

  String _safeError(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map) {
        // Common Gemini error envelope
        final err = j['error'];
        if (err is Map) {
          final msg = err['message']?.toString();
          if (msg != null && msg.isNotEmpty) return msg;
        }
        final msg = j['message']?.toString();
        if (msg != null && msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return body;
  }
}
