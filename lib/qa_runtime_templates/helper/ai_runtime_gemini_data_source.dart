import 'dart:convert';
import 'dart:io';

import 'ai_prompt_builder.dart';
import 'ai_runtime_next_action_payload.dart';
import 'ai_runtime_project_snapshot_builder.dart';
import 'ai_runtime_settings.dart';

class AiRuntimeGeminiDataSource {
  final AiRuntimeSettings settings;

  const AiRuntimeGeminiDataSource({required this.settings});

  Future<RuntimeNextActionPayload> requestNextAction({
    required RuntimePlannerTurnInput input,
  }) async {
    if (!settings.hasGeminiApiKey) {
      return heuristicFallbackForInput(
        input: input,
        reason: 'Gemini API key missing at runtime.',
        diagnostics: settings.toDebugJson(),
      );
    }

    final plannerPrompt = AiPromptBuilder.buildPlannerInput(
      scenario: input.scenario,
      goal: input.goal,
      semanticNodes: input.semanticNodes,
      actionHistory: input.actionHistory,
      stepIndex: input.stepIndex,
    );

    try {
      final payload = await _buildPayload(plannerPrompt);
      final body = await _post(payload);
      final jsonOut = _extractFirstJson(body);

      if (jsonOut == null) {
        return heuristicFallbackForInput(
          input: input,
          reason: 'Gemini response did not contain structured JSON.',
          diagnostics: {
            'provider': 'gemini',
            'response_excerpt': _truncate(jsonEncode(body)),
          },
        );
      }

      final parsed = RuntimeNextActionPayload.fromModelJson(
        jsonOut,
        diagnostics: {
          'provider': 'gemini',
          'step': input.stepIndex,
        },
      );

      if (parsed.parseError) {
        return heuristicFallbackForInput(
          input: input,
          reason: parsed.parseMessage ?? 'Gemini payload parse error',
          diagnostics: parsed.parseDiagnostics,
        );
      }

      return parsed;
    } catch (e) {
      return heuristicFallbackForInput(
        input: input,
        reason: 'Gemini planner call failed: $e',
        diagnostics: {
          'provider': 'gemini',
          'step': input.stepIndex,
        },
      );
    }
  }

  Future<RuntimeScreenshotReviewPayload> requestScreenshotReview({
    required RuntimeScreenshotReviewInput input,
  }) async {
    // Gemini runtime execution path is intentionally dormant in temporary
    // OpenAI-only mode. Kept for future re-enable.
    return heuristicScreenshotReviewFallback(
      input: input,
      reason: 'Gemini runtime screenshot review is temporarily disabled.',
      diagnostics: {
        'provider': 'gemini',
        'runtime_mode': 'openai_only_temporary',
      },
    );
  }

  Future<Map<String, dynamic>> _post(Map<String, dynamic> payload) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 45);
    try {
      final uri = _buildUri();
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.headers.set('x-goog-api-key', settings.geminiApiKey);
      req.write(jsonEncode(payload));

      final res = await req.close().timeout(const Duration(minutes: 3));
      final text = await utf8.decoder.bind(res).join();

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('HTTP ${res.statusCode}: ${_truncate(text)}');
      }

      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw StateError('Invalid Gemini response JSON root.');
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }

  Uri _buildUri() {
    final endpoint = settings.geminiEndpoint.trim();
    if (endpoint.contains(':generateContent')) {
      return Uri.parse(endpoint);
    }

    final normalized = endpoint.endsWith('/') ? endpoint.substring(0, endpoint.length - 1) : endpoint;
    return Uri.parse('$normalized/models/${settings.effectiveModel}:generateContent');
  }

  Future<Map<String, dynamic>> _buildPayload(String plannerPrompt) async {
    final snapshotParts = await AiRuntimeProjectSnapshotBuilder.buildGeminiTextParts(
      projectRoot: Directory.current.path,
    );

    return {
      'system_instruction': {
        'parts': [
          {'text': _systemInstruction}
        ]
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': plannerPrompt},
            ...snapshotParts,
          ]
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'maxOutputTokens': settings.maxOutputTokens,
        'responseJsonSchema': {
          'type': 'object',
          'properties': {
            'thought_process': {'type': 'string'},
            'action': {
              'type': 'object',
              'properties': {
                'action': {'type': 'string'},
                'target': {
                  'type': 'object',
                  'properties': {
                    'strategy': {'type': 'string'},
                    'value': {'type': 'string'},
                    'x': {'type': 'number'},
                    'y': {'type': 'number'},
                  },
                  'required': ['strategy'],
                },
                'target_id': {'type': 'string'},
                'input_text': {'type': 'string'},
                'fallback_strategy': {'type': 'string'},
                'direction': {'type': 'string'},
                'duration_ms': {'type': 'number'},
                'reason': {'type': 'string'},
              },
              'required': ['action'],
            },
          },
          'required': ['thought_process', 'action'],
        },
      },
    };
  }

  Map<String, dynamic>? _extractFirstJson(Map<String, dynamic> response) {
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

        final candidate = _extractFirstJsonObject(text);
        if (candidate == null) continue;

        try {
          final decoded = jsonDecode(candidate);
          if (decoded is Map<String, dynamic>) return decoded;
        } catch (_) {}
      }
    }

    return null;
  }

  String? _extractFirstJsonObject(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    return text.substring(start, end + 1);
  }

  String _truncate(String value, {int maxChars = 1400}) {
    final t = value.trim();
    if (t.length <= maxChars) return t;
    return '${t.substring(0, maxChars)}...';
  }

  static const String _systemInstruction =
      'You are a strict mobile exploratory QA planner. Decide ONE next action only and return strict JSON. '
      'Use the target locator contract with action.target.strategy in '
      '[semantic_id, by_key, by_type, by_text, by_tooltip, coordinates]. '
      'For non-coordinate strategies provide target.value; for coordinates provide target.x/target.y. '
      'For compatibility also set target_id when strategy=semantic_id. '
      'Use finish_bug for critical blockers and finish_success when exploration is sufficiently complete.';
}
