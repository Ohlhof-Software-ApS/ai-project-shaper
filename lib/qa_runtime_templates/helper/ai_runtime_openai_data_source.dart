import 'dart:convert';
import 'dart:io';

import 'ai_prompt_builder.dart';
import 'ai_runtime_next_action_payload.dart';
import 'ai_runtime_project_snapshot_builder.dart';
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
      final payload = await _buildNextActionRequestPayload(plannerPrompt);
      final body = await _post(payload);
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

      final parsed = RuntimeNextActionPayload.fromModelJson(
        jsonOut,
        diagnostics: {
          'provider': 'openai',
          'step': input.stepIndex,
        },
      );

      if (parsed.parseError) {
        return heuristicFallbackForInput(
          input: input,
          reason: parsed.parseMessage ?? 'OpenAI payload parse error',
          diagnostics: parsed.parseDiagnostics,
        );
      }

      return parsed;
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

  Future<RuntimeScreenshotReviewPayload> requestScreenshotReview({
    required RuntimeScreenshotReviewInput input,
  }) async {
    if (!settings.hasOpenAiApiKey) {
      return heuristicScreenshotReviewFallback(
        input: input,
        reason: 'OpenAI API key missing at runtime.',
        diagnostics: settings.toDebugJson(),
      );
    }

    try {
      final payload = await _buildScreenshotReviewRequestPayload(input);
      final body = await _post(payload);
      final jsonOut = _extractFirstJson(body);

      if (jsonOut == null) {
        return heuristicScreenshotReviewFallback(
          input: input,
          reason: 'OpenAI screenshot review response did not contain structured JSON.',
          diagnostics: {
            'provider': 'openai',
            'response_excerpt': _truncate(jsonEncode(body)),
            'step': input.stepIndex,
            'screenshotName': input.screenshotName,
          },
        );
      }

      final parsed = RuntimeScreenshotReviewPayload.fromModelJson(
        jsonOut,
        diagnostics: {
          'provider': 'openai',
          'step': input.stepIndex,
          'screenshotName': input.screenshotName,
        },
      );

      if (parsed.parseError) {
        return heuristicScreenshotReviewFallback(
          input: input,
          reason: parsed.parseMessage ?? 'OpenAI screenshot review parse error',
          diagnostics: parsed.parseDiagnostics,
        );
      }

      return parsed;
    } catch (e) {
      return heuristicScreenshotReviewFallback(
        input: input,
        reason: 'OpenAI screenshot review call failed: $e',
        diagnostics: {
          'provider': 'openai',
          'step': input.stepIndex,
          'screenshotName': input.screenshotName,
        },
      );
    }
  }

  Future<Map<String, dynamic>> _post(Map<String, dynamic> payload) async {
    final client = HttpClient();
    try {
      final uri = Uri.parse(settings.openAiEndpoint);
      final req = await client.postUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${settings.openAiApiKey}');
      req.headers.contentType = ContentType.json;

      req.write(jsonEncode(payload));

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

  Future<Map<String, dynamic>> _buildNextActionRequestPayload(String plannerPrompt) async {
    final snapshotEntries = await _buildFreshProjectSnapshotEntries();

    return {
      'model': settings.effectiveModel,
      'instructions': _systemInstruction,
      'input': [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': plannerPrompt},
            ...snapshotEntries,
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
                  'target': {
                    'type': 'object',
                    'properties': {
                      'strategy': {'type': 'string'},
                      'value': {'type': 'string'},
                      'x': {'type': 'number'},
                      'y': {'type': 'number'},
                    },
                    'required': ['strategy'],
                    'additionalProperties': false,
                  },
                  'target_id': {'type': 'string'},
                  'input_text': {'type': 'string'},
                  'fallback_strategy': {'type': 'string'},
                  'direction': {'type': 'string'},
                  'duration_ms': {'type': 'number'},
                  'reason': {'type': 'string'},
                },
                'required': ['action'],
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

  Future<Map<String, dynamic>> _buildScreenshotReviewRequestPayload(
    RuntimeScreenshotReviewInput input,
  ) async {
    final snapshotEntries = await _buildFreshProjectSnapshotEntries();
    final imageUrl = _asDataUrl(input.imageBase64, input.mimeType);

    final reviewPrompt = '''
Review the provided app screenshot from exploratory runtime step ${input.stepIndex}.

Scenario:
${input.scenario.trim().isEmpty ? '(none)' : input.scenario}

Goal:
${input.goal.trim().isEmpty ? '(none)' : input.goal}

Screenshot name: ${input.screenshotName}
Review instruction:
${input.reviewInstruction.trim().isEmpty ? 'Check for obvious UI/functionality issues visible in this state.' : input.reviewInstruction}

Return strict JSON with score (0..100), passed_int (0|1), summary.
''';

    return {
      'model': settings.effectiveModel,
      'instructions': _reviewSystemInstruction,
      'input': [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': reviewPrompt.trim()},
            {'type': 'input_image', 'image_url': imageUrl},
            ...snapshotEntries,
          ],
        }
      ],
      'max_output_tokens': settings.maxOutputTokens,
      'reasoning': {'effort': settings.openAiReasoningEffort},
      'text': {
        'verbosity': settings.openAiVerbosity,
        'format': {
          'type': 'json_schema',
          'name': 'qa_runtime_screenshot_review',
          'strict': true,
          'schema': {
            'type': 'object',
            'properties': {
              'thought_process': {'type': 'string'},
              'score': {'type': 'number'},
              'passed_int': {'type': 'number'},
              'summary': {'type': 'string'},
            },
            'required': ['thought_process', 'score', 'passed_int', 'summary'],
            'additionalProperties': false,
          },
        },
      },
    };
  }

  Future<List<Map<String, dynamic>>> _buildFreshProjectSnapshotEntries() async {
    // IMPORTANT: This runtime attachment format MUST mirror the regular app
    // OpenAI payload contract exactly:
    // - one `input_text` entry per file
    // - each entry text:
    //   //beginning of new file. file name: <path>\n\n<content>
    return AiRuntimeProjectSnapshotBuilder.buildOpenAiFileEntries(
      projectRoot: Directory.current.path,
    );
  }

  String _asDataUrl(String b64, String mimeType) {
    final t = b64.trim();
    if (t.startsWith('data:')) return t;
    return 'data:$mimeType;base64,$t';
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
      'You are a strict mobile exploratory QA planner. Decide ONE next action only and return strict JSON. '
      'Use the target locator contract: target.strategy in '
      '[semantic_id, by_key, by_type, by_text, by_tooltip, coordinates]. '
      'For non-coordinate strategies provide target.value. '
      'For coordinates provide target.x and target.y. '
      'For compatibility, also provide target_id when target.strategy=semantic_id. '
      'Keep thought_process concise and actionable. '
      'Use finish_bug for critical blockers and finish_success only when exploration is sufficiently complete.';

  static const String _reviewSystemInstruction =
      'You are a strict QA screenshot reviewer operating inside exploratory runtime. '
      'Score the screenshot from 0..100 where <50 means fail. '
      'Return concise evidence-based summary and passed_int (1 for score>=50 else 0).';
}
