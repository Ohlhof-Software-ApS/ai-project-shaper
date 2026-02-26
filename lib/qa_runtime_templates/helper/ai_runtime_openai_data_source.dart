import 'dart:convert';
import 'dart:io';

import 'ai_prompt_builder.dart';
import 'ai_runtime_next_action_payload.dart';
import 'ai_runtime_settings.dart';

class AiRuntimeOpenAiDataSource {
  final AiRuntimeSettings settings;

  const AiRuntimeOpenAiDataSource({required this.settings});

  Future<RuntimeNextActionPayload> requestNextAction({
    required RuntimePlannerTurnInput input,
  }) async {
    if (!settings.hasOpenAiApiKey) {
      return heuristicFallbackForInput(
        input: input,
        reason: 'OpenAI API key missing at runtime.',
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
      final body = await _post(plannerPrompt);
      final jsonOut = _extractFirstJson(body);

      if (jsonOut == null) {
        return heuristicFallbackForInput(
          input: input,
          reason: 'OpenAI response did not contain structured JSON.',
          diagnostics: {
            'provider': 'openai',
            'response_excerpt': _truncate(jsonEncode(body)),
          },
        );
      }

      final payload = RuntimeNextActionPayload.fromModelJson(
        jsonOut,
        diagnostics: {
          'provider': 'openai',
          'step': input.stepIndex,
        },
      );

      if (payload.parseError) {
        return heuristicFallbackForInput(
          input: input,
          reason: payload.parseMessage ?? 'OpenAI payload parse error',
          diagnostics: payload.parseDiagnostics,
        );
      }

      return payload;
    } catch (e) {
      return heuristicFallbackForInput(
        input: input,
        reason: 'OpenAI planner call failed: $e',
        diagnostics: {
          'provider': 'openai',
          'step': input.stepIndex,
        },
      );
    }
  }

  Future<Map<String, dynamic>> _post(String plannerPrompt) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse(settings.openAiEndpoint);
      final req = await client.postUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${settings.openAiApiKey}');
      req.headers.contentType = ContentType.json;

      req.write(jsonEncode(_buildPayload(plannerPrompt)));

      final res = await req.close();
      final text = await utf8.decoder.bind(res).join();

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw StateError('HTTP ${res.statusCode}: ${_truncate(text)}');
      }

      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw StateError('Invalid OpenAI response JSON root.');
      }
      return decoded;
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic> _buildPayload(String plannerPrompt) {
    return {
      'model': settings.effectiveModel,
      'instructions': _systemInstruction,
      'input': [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': plannerPrompt}
          ],
        }
      ],
      'max_output_tokens': settings.maxOutputTokens,
      'reasoning': {'effort': settings.openAiReasoningEffort},
      'text': {
        'verbosity': settings.openAiVerbosity,
        'format': {
          'type': 'json_schema',
          'name': 'qa_runtime_next_action',
          'strict': true,
          'schema': {
            'type': 'object',
            'properties': {
              'thought_process': {'type': 'string'},
              'action': {
                'type': 'object',
                'properties': {
                  'action': {'type': 'string'},
                  'target_id': {'type': 'string'},
                  'input_text': {'type': 'string'},
                  'fallback_strategy': {'type': 'string'},
                  'direction': {'type': 'string'},
                  'duration_ms': {'type': 'number'},
                  'reason': {'type': 'string'},
                },
                'required': [
                  'action',
                  'target_id',
                  'input_text',
                  'fallback_strategy',
                  'direction',
                  'duration_ms',
                  'reason'
                ],
                'additionalProperties': false,
              },
            },
            'required': ['thought_process', 'action'],
            'additionalProperties': false,
          },
        },
      },
    };
  }

  Map<String, dynamic>? _extractFirstJson(Map<String, dynamic> response) {
    final output = response['output'];
    if (output is! List) return null;

    for (final item in output) {
      if (item is! Map) continue;
      final content = item['content'];
      if (content is! List) continue;

      for (final part in content) {
        if (part is! Map) continue;

        final jsonPart = part['json'];
        if (jsonPart is Map<String, dynamic>) return jsonPart;

        final textPart = part['text'];
        if (textPart is String) {
          final candidate = _extractFirstJsonObject(textPart);
          if (candidate != null) {
            try {
              final decoded = jsonDecode(candidate);
              if (decoded is Map<String, dynamic>) return decoded;
            } catch (_) {}
          }
        }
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
      'You are a strict mobile exploratory QA planner. Decide ONE next action only. '
      'Return structured JSON. Keep thought_process short and actionable. '
      'Prefer semantic target_id for interactions. '
      'Use finish_bug for critical blockers and finish_success when exploration is sufficiently complete.';
}
