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

  /// Maximum number of long-decode continuation hops (32K per non-streaming hop;
  /// 32 hops = 1M tokens max).
  final int maxContinuationHops;

  GeminiApiClient({
    required this.apiKey,
    http.Client? httpClient,
    this.baseUrl = 'https://generativelanguage.googleapis.com/v1beta',
    this.requestTimeout = const Duration(minutes: 30),
    this.maxContinuationHops = 32,
  }) : _http = (httpClient ?? http.Client());

  /// Calls models/{model}:generateContent with [payload].
  ///
  /// Automatically handles Gemini 4 Carbon Long Decode (`finishReason == "CONTINUATION"`)
  /// by resending the exact original payload with the top-level `continuationToken`
  /// and merging all generated parts into a single unified response map.
  Future<Map<String, dynamic>> generateContent({
    required String model,
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('$baseUrl/models/$model:generateContent');

    final accumulatedParts = <Map<String, dynamic>>[];
    final accumulatedGroundingChunks = <dynamic>[];
    String? continuationToken;
    Map<String, dynamic>? lastResponse;
    int? initialPromptTokenCount;
    int totalPromptTokenCount = 0;
    int totalCandidatesTokenCount = 0;
    int totalThoughtsTokenCount = 0;

    for (var hop = 0; hop < maxContinuationHops; hop++) {
      // Rule 1 of Long Decode: Send the exact original request on every hop,
      // adding ONLY the latest top-level continuationToken.
      final hopPayload = Map<String, dynamic>.from(payload);
      if (continuationToken != null && continuationToken.isNotEmpty) {
        hopPayload['continuationToken'] = continuationToken;
      }

      final resp = await _post(uri, hopPayload);
      lastResponse = resp;

      // Track usage metadata across hops
      final usage = resp['usageMetadata'];
      if (usage is Map<String, dynamic>) {
        final pTokens = (usage['promptTokenCount'] as int?) ?? 0;
        final cTokens = (usage['candidatesTokenCount'] as int?) ?? 0;
        final tTokens = (usage['thoughtsTokenCount'] as int?) ?? 0;
        initialPromptTokenCount ??= pTokens;
        totalPromptTokenCount += pTokens;
        totalCandidatesTokenCount += cTokens;
        totalThoughtsTokenCount += tTokens;
      }

      final candidates = resp['candidates'];
      if (candidates is! List || candidates.isEmpty) {
        break;
      }

      final firstCandidate = candidates.first;
      if (firstCandidate is! Map<String, dynamic>) {
        break;
      }

      // Collect parts from this hop (Note: in a "thinking-only hop", parts may
      // have an empty text string "", which is normal progress).
      final content = firstCandidate['content'];
      if (content is Map<String, dynamic> && content['parts'] is List) {
        for (final part in content['parts'] as List) {
          if (part is Map) {
            accumulatedParts.add(Map<String, dynamic>.from(part));
          }
        }
      }

      // Collect grounding chunks if present
      final groundingMetadata = firstCandidate['groundingMetadata'];
      if (groundingMetadata is Map<String, dynamic>) {
        final chunks = groundingMetadata['groundingChunks'];
        if (chunks is List) {
          accumulatedGroundingChunks.addAll(chunks);
        }
      }

      final finishReason = firstCandidate['finishReason']?.toString();
      final nextToken = firstCandidate['continuationToken']?.toString();

      // Continue ONLY if finishReason is CONTINUATION and a token is provided.
      if (finishReason == 'CONTINUATION' && nextToken != null && nextToken.isNotEmpty) {
        continuationToken = nextToken;
        continue;
      }

      // Generation finished (e.g. STOP, MAX_TOKENS, SAFETY, etc.)
      break;
    }

    if (lastResponse == null) {
      throw UnexpectedResponseException(
        500,
        'No response received from Gemini.',
      );
    }

    // If only 1 hop occurred and we don't need to stitch multiple hops, we still
    // merge contiguous text parts so JSON extraction works seamlessly.
    final mergedResponse = Map<String, dynamic>.from(lastResponse);
    final candidates = mergedResponse['candidates'];
    if (candidates is List && candidates.isNotEmpty && candidates.first is Map) {
      final mergedCandidate = Map<String, dynamic>.from(candidates.first as Map);

      // Stitch all non-thought text parts into a single text part while preserving
      // inlineData or other non-text parts.
      final stitchedParts = _stitchParts(accumulatedParts);

      final existingContent = mergedCandidate['content'];
      final mergedContent = existingContent is Map
          ? Map<String, dynamic>.from(existingContent)
          : <String, dynamic>{'role': 'model'};
      mergedContent['parts'] = stitchedParts;
      mergedCandidate['content'] = mergedContent;

      if (accumulatedGroundingChunks.isNotEmpty) {
        final existingGrounding = mergedCandidate['groundingMetadata'];
        final mergedGrounding =
            existingGrounding is Map ? Map<String, dynamic>.from(existingGrounding) : <String, dynamic>{};
        mergedGrounding['groundingChunks'] = accumulatedGroundingChunks;
        mergedCandidate['groundingMetadata'] = mergedGrounding;
      }

      mergedResponse['candidates'] = [
        mergedCandidate,
        ...candidates.skip(1),
      ];
    }

    if (initialPromptTokenCount != null) {
      mergedResponse['usageMetadata'] = {
        if (lastResponse['usageMetadata'] is Map)
          ...Map<String, dynamic>.from(lastResponse['usageMetadata'] as Map),
        'initialPromptTokenCount': initialPromptTokenCount,
        'promptTokenCount': totalPromptTokenCount,
        'candidatesTokenCount': totalCandidatesTokenCount,
        'thoughtsTokenCount': totalThoughtsTokenCount,
        'totalTokenCount': totalPromptTokenCount + totalCandidatesTokenCount + totalThoughtsTokenCount,
      };
    }

    return mergedResponse;
  }

  /// Combines consecutive text parts across continuation hops into a single
  /// text part so structured JSON split across 32K boundaries forms one string.
  static List<Map<String, dynamic>> _stitchParts(List<Map<String, dynamic>> parts) {
    if (parts.isEmpty) return parts;

    final result = <Map<String, dynamic>>[];
    final textBuffer = StringBuffer();

    void flushText() {
      if (textBuffer.isNotEmpty) {
        result.add({'text': textBuffer.toString()});
        textBuffer.clear();
      }
    }

    for (final part in parts) {
      final isThought = part['thought'] == true;
      if (isThought) {
        flushText();
        result.add(part);
        continue;
      }

      if (part.containsKey('text') && part['text'] is String && part.length == 1) {
        final t = part['text'] as String;
        if (t.isNotEmpty) {
          textBuffer.write(t);
        }
      } else {
        flushText();
        result.add(part);
      }
    }

    flushText();
    return result;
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
    // 1. Try combined raw text across all non-thought parts first (critical for
    // multi-part or long-decode stitched responses).
    final combined = extractRawText(response);
    if (combined != null) {
      final parsed = _tryParseJsonObject(combined);
      if (parsed != null) return parsed;
    }

    // 2. Fallback: check individual parts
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
        if (p['thought'] == true) continue;
        final text = p['text'];
        if (text is! String) continue;
        final parsed = _tryParseJsonObject(text);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static Map<String, dynamic>? _tryParseJsonObject(String raw) {
    var t = raw.trim();
    if (t.startsWith('```')) {
      final firstNewline = t.indexOf('\n');
      if (firstNewline != -1) {
        t = t.substring(firstNewline + 1).trim();
      }
      if (t.endsWith('```')) {
        t = t.substring(0, t.length - 3).trim();
      }
    }
    if (t.startsWith('{') && t.endsWith('}')) {
      try {
        return jsonDecode(t) as Map<String, dynamic>;
      } catch (_) {}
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
      if (p is Map && p['thought'] != true && p['text'] is String) {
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
