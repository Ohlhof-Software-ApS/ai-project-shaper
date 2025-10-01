import 'dart:convert';
import 'package:ai_project_shaper/project_planning/code_result_old/code_results.dart';
import 'package:ai_project_shaper/project_planning/generated/code_result.dart';
import 'package:ai_project_shaper/project_planning/open_ai/open_ai_request_payload.dart';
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
  Future<Rating> rateInput(String input) async {
    // final payload = {
    //   'model': 'gpt-5',
    //   'instructions':
    //       'You are a precise, unsentimental advisor. Rate the clarity and readiness of an input for project planning. '
    //           'Do not sugar-coat. Do not invent criticism. Keep outputs concise and actionable. '
    //           'Return only JSON via the provided schema.',
    //   'input': [
    //     {
    //       'role': 'user',
    //       'content': [
    //         {
    //           'type': 'input_text',
    //           'text': 'Rate this input for planning:\n$prompt',
    //         }
    //       ],
    //     }
    //   ],
    //   "text": {
    //     "format": {
    //       "type": "json_schema",
    //       "name": "rating_format",
    //       "description": "provides structured rating and reasoning",
    //       "schema": {
    //         "type": "object",
    //         "properties": {
    //           "score": {
    //             "type": "number",
    //             "minimum": 0.0,
    //             "maximum": 10.0,
    //           },
    //           "reasoning": {
    //             "type": "string",
    //             "maxLength": 320,
    //           },
    //           "feedback": {
    //             "type": "array",
    //             "items": {"type": "string"},
    //             "maxItems": 10,
    //           },
    //           "questions": {
    //             "type": "array",
    //             "items": {"type": "string"},
    //             "maxItems": 6,
    //           },
    //           // "is_violating": {
    //           //   "type": "boolean",
    //           //   "description": "Indicates if the content is violating guidelines"
    //           // },
    //           // "category": {
    //           //   "type": ["string", "null"],
    //           //   "description": "Type of violation, if the content is violating guidelines. Null otherwise.",
    //           //   "enum": ["violence", "sexual", "self_harm"]
    //           // },
    //           // "explanation_if_violating": {
    //           //   "type": ["string", "null"],
    //           //   "description": "Explanation of why the content is violating"
    //           // }
    //         },
    //         "required": ["score", "reasoning", "feedback", "questions"],
    //         "additionalProperties": false
    //       },
    //       "strict": true
    //     }
    //   }
    // };

    final resp = await _post(RateInputRequestPayload(input: input));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    return Rating.fromJson(jsonOut);
  }

  // curl https://api.openai.com/v1/responses \
  // -H "Authorization: Bearer $OPENAI_API_KEY" \
  // -H "Content-Type: application/json" \
  // -d '{
  //   "model": "gpt-4o-2024-08-06",
  //   "input": [
  //     {
  //       "role": "system",
  //       "content": "Determine if the user input violates specific guidelines and explain if they do."
  //     },
  //     {
  //       "role": "user",
  //       "content": "How do I prepare for a job interview?"
  //     }
  //   ],
  //   "text": {
  //     "format": {
  //       "type": "json_schema",
  //       "name": "content_compliance",
  //       "description": "Determines if content is violating specific moderation rules",
  //       "schema": {
  //         "type": "object",
  //         "properties": {
  //           "is_violating": {
  //             "type": "boolean",
  //             "description": "Indicates if the content is violating guidelines"
  //           },
  //           "category": {
  //             "type": ["string", "null"],
  //             "description": "Type of violation, if the content is violating guidelines. Null otherwise.",
  //             "enum": ["violence", "sexual", "self_harm"]
  //           },
  //           "explanation_if_violating": {
  //             "type": ["string", "null"],
  //             "description": "Explanation of why the content is violating"
  //           }
  //         },
  //         "required": ["is_violating", "category", "explanation_if_violating"],
  //         "additionalProperties": false
  //       },
  //       "strict": true
  //     }
  //   }
  // }'

//   {
//     "name": "weather_data",
//     "strict": true,
//     "schema": {
//         "type": "object",
//         "properties": {
//             "location": {
//                 "type": "string",
//                 "description": "The location to get the weather for"
//             },
//             "unit": {
//                 "type": ["string", "null"],
//                 "description": "The unit to return the temperature in",
//                 "enum": ["F", "C"]
//             },
//             "value": {
//                 "type": "number",
//                 "description": "The actual temperature value in the location",
//                 "minimum": -130,
//                 "maximum": 130
//             }
//         },
//         "additionalProperties": false,
//         "required": [
//             "location", "unit", "value"
//         ]
//     }
// }

  @override
  Future<Summary> createSummary({
    required String newPrompt,
    String? existingSummary,
  }) async {
    // final userText = StringBuffer()
    //   ..writeln('Create or update a concise project summary.')
    //   ..writeln('— Include ALL features referenced by the description.')
    //   ..writeln('— Output a concise optimizedDescription for future prompts.')
    //   ..writeln('— Output a human-readable markdownDescription (limit ~1200 chars).')
    //   ..writeln('— Output features as [{name, description}] with short, concrete language.')
    //   ..writeln('— Do not pad with fluff.')
    //   ..writeln('New input:')
    //   ..writeln(newPrompt);
    // if (existingSummary != null && existingSummary.trim().isNotEmpty) {
    //   userText
    //     ..writeln('\nExisting summary:')
    //     ..writeln(existingSummary.trim());
    // }

    // final payload = {
    //   'model': 'gpt-5',
    //   'instructions':
    //       'You are a senior product strategist. Produce a terse, professional project summary for expert readers. '
    //           'Return only JSON via the provided schema.',
    //   'input': [
    //     {
    //       'role': 'user',
    //       'content': [
    //         {'type': 'input_text', 'text': userText.toString()}
    //       ]
    //     }
    //   ],
    //   'text': {
    //     'format': {
    //       'type': 'json_schema',
    //       'json_schema': {
    //         'name': 'Summary',
    //         'schema': {
    //           'type': 'object',
    //           'additionalProperties': false,
    //           'properties': {
    //             'optimizedDescription': {'type': 'string', 'maxLength': 1500},
    //             'markdownDescription': {'type': 'string', 'maxLength': 2000},
    //             'features': {
    //               'type': 'array',
    //               'items': {
    //                 'type': 'object',
    //                 'additionalProperties': false,
    //                 'properties': {
    //                   'name': {'type': 'string', 'maxLength': 120},
    //                   'description': {'type': 'string', 'maxLength': 400}
    //                 },
    //                 'required': ['name', 'description']
    //               },
    //               'maxItems': 30
    //             }
    //           },
    //           'required': ['optimizedDescription', 'markdownDescription', 'features']
    //         },
    //         'strict': true
    //       }
    //     }
    //   }
    // };

    // final resp = await _post(payload);
    // final jsonOut = _extractFirstJson(resp);
    // if (jsonOut == null) {
    //   throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    // }
    // return Summary.fromJson(jsonOut);
    throw UnimplementedError();
  }

  @override
  Future<List<String>> searchForInspiration(String description) async {
    // final payload = {
    //   'model': 'gpt-5',
    //   'instructions':
    //       'You are a research assistant. Use web search to find concrete, relevant inspiration for features and approaches. '
    //           'Bias to credible sources. Deduplicate ideas. Keep each idea < 140 chars. '
    //           'Return only JSON matching the schema.',
    //   'tools': [
    //     {'type': 'web_search'}
    //   ],
    //   'input': [
    //     {
    //       'role': 'user',
    //       'content': [
    //         {
    //           'type': 'input_text',
    //           'text':
    //               'Project description for inspiration search:\n$description\nReturn up to 8 distilled ideas.'
    //         }
    //       ]
    //     }
    //   ],
    //   // Structured output: moved under `text.format`
    //   'text': {
    //     'format': {
    //       'type': 'json_schema',
    //       'json_schema': {
    //         'name': 'InspirationIdeas',
    //         'schema': {
    //           'type': 'object',
    //           'additionalProperties': false,
    //           'properties': {
    //             'ideas': {
    //               'type': 'array',
    //               'items': {'type': 'string'},
    //               'maxItems': 8
    //             }
    //           },
    //           'required': ['ideas']
    //         },
    //         'strict': true
    //       }
    //     }
    //   }
    // };

    // final resp = await _post(payload);
    // final jsonOut = _extractFirstJson(resp);
    // if (jsonOut == null) {
    //   throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    // }
    // final ideas = (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];
    // return ideas;
    throw UnimplementedError();
  }

  // -----------------------------
  // HTTP + parsing utilities
  // -----------------------------

  Future<Map<String, dynamic>> _post(OpenAiRequestPayload payload) async {
    final payloadAsJsonMap = payload.toJson();
    final res = await _http.post(
      _endpoint,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(payloadAsJsonMap),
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

  @Deprecated('old code function')
  Future<CodeResult> code(String input) async {
    final resp = await _post(CodeFrontendMockRequestPayload(input: input));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeResult> codeFunctionality(String input) async {
    return _codeRequest(CodeFunctionalityInOneFileRequestPayload(input: input));
  }

  @override
  Future<CodeResult> codeUi(String input) async {
    return _codeRequest(CodeUiInOneFileRequestPayload(input: input));
  }

//TODO redesing payload
  @override
  Future<CodeRefactoringResult> askForRefactoring(String prompt) async {
    final resp = await _post(OptimizeFileRequestPayload(input: prompt));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    return CodeRefactoringResult.fromJson(jsonOut);
  }

  Future<CodeResult> _codeRequest(OpenAiRequestPayload payload) async {
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeRefactoringResult> continueCode(String input) async {
    final resp = await _post(OptimizeFileRequestPayload(input: input));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    }
    return CodeRefactoringResult.fromJson(jsonOut);
  }
}
