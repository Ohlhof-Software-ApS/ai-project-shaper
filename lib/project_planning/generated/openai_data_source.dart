import 'dart:convert';
import 'package:http/http.dart' as http;

import 'ai_data_source_2.dart';
import 'rating.dart';
import 'summary.dart';
import 'feature.dart';
import 'ai_exceptions.dart';

/// Concrete implementation of AiDataSource using OpenAI Responses API (v1/responses) with GPT-5.
class OpenAiDataSource implements AiDataSource {
  final String apiKey;
  final http.Client _http;
  final Uri _endpoint;

  OpenAiDataSource({
    required this.apiKey,
    http.Client? httpClient,
    String baseUrl = 'https://api.openai.com/v1/responses',
  })  : _http = httpClient ?? http.Client(),
        _endpoint = Uri.parse(baseUrl);

  // -----------------------------
  // Public API
  // -----------------------------

  @override
  Future<Rating> rateInput(String prompt) async {
    final payload = {
      'model': 'gpt-5',
      'instructions':
          'You are a precise, unsentimental advisor. Rate the clarity and readiness of an input for project planning. '
              'Do not sugar-coat. Do not invent criticism. Keep outputs concise and actionable. '
              'Return only JSON via the provided schema.',
      'input': [
        {
          'role': 'user',
          'content': [
            {
              'type': 'input_text',
              'text': 'Rate this input for planning:\n$prompt',
            }
          ],
        }
      ],
      // Structured output: moved under `text.format`
      'text': {
        'format': {
          'type': 'json_schema',
          'name': 'Rating',
          'schema': {
            'type': 'object',
            'additionalProperties': false,
            'properties': {
              'score': {'type': 'number', 'minimum': 0, 'maximum': 10},
              'reasoning': {'type': 'string', 'maxLength': 320},
              'feedback': {
                'type': 'array',
                'items': {'type': 'string'},
                'maxItems': 10
              },
              'questions': {
                'type': 'array',
                'items': {'type': 'string'},
                'maxItems': 6
              }
            },
            'required': ['score', 'reasoning', 'feedback']
          },
          'strict': true
        }
      }
    };

    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary({
    required String newPrompt,
    String? existingSummary,
  }) async {
    final userText = StringBuffer()
      ..writeln('Create or update a concise project summary.')
      ..writeln('— Include ALL features referenced by the description.')
      ..writeln('— Output a concise optimizedDescription for future prompts.')
      ..writeln('— Output a human-readable markdownDescription (limit ~1200 chars).')
      ..writeln('— Output features as [{name, description}] with short, concrete language.')
      ..writeln('— Do not pad with fluff.')
      ..writeln('New input:')
      ..writeln(newPrompt);
    if (existingSummary != null && existingSummary.trim().isNotEmpty) {
      userText
        ..writeln('\nExisting summary:')
        ..writeln(existingSummary.trim());
    }

    final payload = {
      'model': 'gpt-5',
      'instructions':
          'You are a senior product strategist. Produce a terse, professional project summary for expert readers. '
              'Return only JSON via the provided schema.',
      'input': [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': userText.toString()}
          ]
        }
      ],
      // Structured output: moved under `text.format`
      'text': {
        'format': {
          'type': 'json_schema',
          'json_schema': {
            'name': 'Summary',
            'schema': {
              'type': 'object',
              'additionalProperties': false,
              'properties': {
                'optimizedDescription': {'type': 'string', 'maxLength': 1500},
                'markdownDescription': {'type': 'string', 'maxLength': 2000},
                'features': {
                  'type': 'array',
                  'items': {
                    'type': 'object',
                    'additionalProperties': false,
                    'properties': {
                      'name': {'type': 'string', 'maxLength': 120},
                      'description': {'type': 'string', 'maxLength': 400}
                    },
                    'required': ['name', 'description']
                  },
                  'maxItems': 30
                }
              },
              'required': ['optimizedDescription', 'markdownDescription', 'features']
            },
            'strict': true
          }
        }
      }
    };

    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    return Summary.fromJson(jsonOut);
  }

  @override
  Future<List<String>> searchForInspiration(String description) async {
    final payload = {
      'model': 'gpt-5',
      'instructions':
          'You are a research assistant. Use web search to find concrete, relevant inspiration for features and approaches. '
              'Bias to credible sources. Deduplicate ideas. Keep each idea < 140 chars. '
              'Return only JSON matching the schema.',
      'tools': [
        {'type': 'web_search'}
      ],
      'input': [
        {
          'role': 'user',
          'content': [
            {
              'type': 'input_text',
              'text':
                  'Project description for inspiration search:\n$description\nReturn up to 8 distilled ideas.'
            }
          ]
        }
      ],
      // Structured output: moved under `text.format`
      'text': {
        'format': {
          'type': 'json_schema',
          'json_schema': {
            'name': 'InspirationIdeas',
            'schema': {
              'type': 'object',
              'additionalProperties': false,
              'properties': {
                'ideas': {
                  'type': 'array',
                  'items': {'type': 'string'},
                  'maxItems': 8
                }
              },
              'required': ['ideas']
            },
            'strict': true
          }
        }
      }
    };

    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    final ideas = (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];
    return ideas;
  }

  // -----------------------------
  // HTTP + parsing utilities
  // -----------------------------

  Future<Map<String, dynamic>> _post(Map<String, dynamic> payload) async {
    final res = await _http.post(
      _endpoint,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(payload),
    );

    if (res.statusCode == 401) {
      throw UnauthorizedException(_safeErrorMessage(res.body));
    }
    if (res.statusCode == 429) {
      throw RateLimitException(_safeErrorMessage(res.body));
    }
    if (res.statusCode == 400) {
      throw BadRequestException(_safeErrorMessage(res.body));
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw UnexpectedResponseException(res.statusCode, _safeErrorMessage(res.body));
    }

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (e) {
      throw UnexpectedResponseException(res.statusCode, 'Invalid JSON response');
    }
  }

  // The Responses API returns: { output: [ { content: [ { type: 'output_json', json: {...} } ] } ] }
  // Extract the first JSON content part.
  Map<String, dynamic>? _extractFirstJson(Map<String, dynamic> resp) {
    final output = resp['output'];
    if (output is! List) return null;
    for (final item in output) {
      final content = (item is Map) ? item['content'] : null;
      if (content is! List) continue;
      for (final part in content) {
        if (part is Map) {
          final jsonPart = part['json'];
          if (jsonPart is Map<String, dynamic>) {
            return jsonPart;
          }
          // Fallback: try to parse text if it looks like JSON
          final text = part['text'];
          if (text is String) {
            final t = text.trim();
            if (t.startsWith('{') && t.endsWith('}')) {
              try {
                return jsonDecode(t) as Map<String, dynamic>;
              } catch (_) {}
            }
          }
        }
      }
    }
    return null;
  }

  String _safeErrorMessage(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['error'] is Map && j['error']['message'] is String) {
        return j['error']['message'] as String;
      }
    } catch (_) {}
    return body;
  }
}
