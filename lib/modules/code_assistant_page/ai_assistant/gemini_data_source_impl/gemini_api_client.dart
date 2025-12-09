//beginning of new file. file name: /Users/frankohlhof/Development/internal/ai_project_shaper/lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart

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

  /// Calls models/{model}:predict with [payload].
  /// Used for image generation models (e.g., gemini-3-pro-image-preview / imagen-3).
  Future<Map<String, dynamic>> predict({
    required String model,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('$baseUrl/models/$model:predict');
    return _post(uri, payload);
  }

  Future<Map<String, dynamic>> _post(Uri uri, Map<String, dynamic> payload) async {
    http.Response res;
    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey,
      };

      var body = jsonEncode(payload);
      res = await _http
          .post(
            uri,
            headers: headers,
            body: body,
          )
          .timeout(requestTimeout);
    } on TimeoutException {
      throw AiApiException(408, 'Request timeout contacting Gemini. Please try again.');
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
