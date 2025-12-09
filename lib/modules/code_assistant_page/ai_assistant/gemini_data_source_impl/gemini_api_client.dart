import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';

/// Minimal Gemini API client for text (GenerateContent) and utility helpers.
class GeminiApiClient {
  final String apiKey;
  final http.Client _http;
  final String baseUrl; // e.g., https://generativelanguage.googleapis.com/v1beta

  /// Request timeout for network calls (POST generateContent). Defaults to 30s.
  final Duration requestTimeout;

  GeminiApiClient({
    required this.apiKey,
    http.Client? httpClient,
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    this.requestTimeout = const Duration(seconds: 30),
  }) : _http = (httpClient ?? http.Client());

  /// Calls models/{model}:generateContent with [payload].
  Future<Map<String, dynamic>> generateContent({
    required String model,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('$baseUrl/models/$model:generateContent?key=$apiKey');

    http.Response res;
    try {
      res = await _http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              // Some clients use the query param key only, but keep header for compatibility
              // with various gateways/proxies.
            },
            body: jsonEncode(payload),
          )
          .timeout(requestTimeout);
    } on TimeoutException {
      throw AiApiException(408, 'Request timeout contacting Gemini ($model). Please try again.');
    } on SocketException catch (e) {
      throw AiApiException(503, 'Network error contacting Gemini: ${e.message}');
    } on http.ClientException catch (e) {
      throw AiApiException(503, 'Network error contacting Gemini: ${e.message}');
    }

    if (res.statusCode == 401) throw UnauthorizedException(_safeError(res.body));
    if (res.statusCode == 429) throw RateLimitException(_safeError(res.body));
    if (res.statusCode == 400) throw BadRequestException(_safeError(res.body));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw UnexpectedResponseException(res.statusCode, _safeError(res.body));
    }

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw UnexpectedResponseException(res.statusCode, 'Invalid JSON response from Gemini');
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
//TODO Add x-goog-api-key header support to GeminiApiClient while keeping the existing ?key= query parameter. In generateContent(), set headers to include both 'Content-Type': 'application/json' and 'x-goog-api-key': apiKey. Keep the current URI with ?key= to satisfy the dual mechanism requirement. Do not change timeout or error mapping.
