import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/image_generation_options.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/shared_instructions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/structured_call.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/lyceum_data_source/lyceum_models.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';
import 'package:http/http.dart' as http;
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/lyceum_data_source/chat_completions_stream.dart';

/// Data source connecting to Lyceum Technology (EU-hosted serverless inference)
/// via its OpenAI-compatible /chat/completions endpoint.
class LyceumDataSource implements AiDataSource {
  @override
  final String projectRoot;

  @override
  final String additionalInstructions;

  final String apiKey;
  final String baseUrl;
  final String model;
  final int maxOutputTokens;
  final Duration requestTimeout;
  final http.Client _http;
  final bool useStreaming;

  LyceumDataSource({
    required this.projectRoot,
    required this.additionalInstructions,
    required this.apiKey,
    String? baseUrl,
    String? model,
    this.maxOutputTokens = 65536,
    this.requestTimeout = const Duration(minutes: 60),
    this.useStreaming = true,
    http.Client? httpClient,
  })  : baseUrl = _normalizeBaseUrl(baseUrl ?? 'https://api.lyceum.technology/openai/v1'),
        model = (model != null && model.trim().isNotEmpty) ? model.trim() : LyceumModels.defaultModel,
        _http = httpClient ?? http.Client();

  static String _normalizeBaseUrl(String raw) {
    var b = raw.trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    const suffix = '/chat/completions';
    if (b.toLowerCase().endsWith(suffix)) {
      b = b.substring(0, b.length - suffix.length);
      while (b.endsWith('/')) {
        b = b.substring(0, b.length - 1);
      }
    }
    return b;
  }

  Uri get _chatCompletionsUri => Uri.parse('$baseUrl/chat/completions');

  // ---------------------------------------------------------------------
  // Build: structured stages
  // ---------------------------------------------------------------------

  @override
  Future<StructuredCallResult> executeStructured(
    StructuredCallPart part, {
    required String input,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    List<ContextImage>? contextImages,
    String? conversationHistoryJson,
  }) async {
    final system =
        '${part.systemInstructions}. Summarize your work in a short commit message and output it in the commit_message property. $additionalInstructions'
            .trim();

    final payload = await _buildPayload(
      system: system,
      input: input,
      projectFiles: projectFiles,
      contextSections: contextSections,
      contextImages: contextImages,
      conversationHistoryJson: conversationHistoryJson,
      responseFormat: _responseFormatFor(part),
    );

    final resp = await _post(payload);
    final text = _extractContentText(resp);
    if (text == null || text.trim().isEmpty) {
      throw _parseFailure('Empty assistant content in Lyceum response.', resp);
    }

    final finish = ((resp['choices'] as List?)?.firstOrNull as Map?)?['finish_reason'];
    if (finish == 'length') {
      throw ResponseParseException(
        'Lyceum output hit max_tokens ($maxOutputTokens) — JSON truncated. Shrink the WP or raise the cap.',
        rawResponse: jsonEncode(resp),
        retryable: false,
        detailsCode: 'LYCEUM_OUTPUT_TRUNCATED',
      );
    }

    final json = _extractJsonObject(text);
    if (json == null) {
      throw _parseFailure('Structured JSON not found in Lyceum response.', resp);
    }

    return StructuredCallResult(
      json: json,
      rawResponseJson: jsonEncode(_normalizeRawResponse(resp, fallbackModel: model)),
    );
  }

  // ---------------------------------------------------------------------
  // Images
  // ---------------------------------------------------------------------

  @override
  Future<ImageResult> createImage(
    String input, {
    ImageGenerationOptions options = const ImageGenerationOptions(),
    List<ContextImage>? contextImages,
  }) async {
    throw UnsupportedError(
      'Lyceum is currently configured as a text and coding model provider. '
      'Please select Gemini or OpenAI in your Image Provider settings.',
    );
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({
    required String input,
    List<ContextImage>? contextImages,
  }) async {
    final system = '${SharedInstructions.imagineArtwork} $additionalInstructions'.trim();

    final payload = await _buildPayload(
      system: system,
      input: input,
      projectFiles: null,
      contextSections: null,
      contextImages: contextImages,
      conversationHistoryJson: null,
      responseFormat: {
        'type': 'json_schema',
        'json_schema': {
          'name': 'artwork_description',
          'description': 'A rich visual description for image generation',
          'schema': _buildSchema(SharedInstructions.imagineArtworkProperties()),
        },
      },
    );

    final resp = await _post(payload);
    final text = _extractContentText(resp);
    if (text == null || text.trim().isEmpty) {
      throw _parseFailure('Empty response for artwork description from Lyceum.', resp);
    }

    final json = _extractJsonObject(text);
    if (json == null) {
      throw _parseFailure('Invalid JSON response for artwork description from Lyceum.', resp);
    }

    final result = ArtworkDescriptionResult.fromJson(json);
    result.rawJson = jsonEncode(_normalizeRawResponse(resp, fallbackModel: model));
    return result;
  }

  // ---------------------------------------------------------------------
  // Ask
  // ---------------------------------------------------------------------

  @override
  Future<SimpleTextResult> genericPrompt(
    String prompt, {
    List<ContextImage>? contextImages,
    bool useGoogleSearch = false,
    String? conversationHistoryJson,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    String? instructionAddendum,
  }) async {
    final instr = SharedInstructions.genericPrompt(
      additionalInstructions,
      instructionAddendum: instructionAddendum,
    );

    final payload = await _buildPayload(
      system: instr,
      input: '### THE CURRENT USER PROMPT ###\n$prompt\n### END CURRENT USER PROMPT ###',
      projectFiles: projectFiles,
      contextSections: contextSections,
      contextImages: contextImages,
      conversationHistoryJson: conversationHistoryJson,
      responseFormat: null,
    );

    final resp = await _post(payload);
    final rawText = (_extractContentText(resp) ?? '').trim();
    final raw = jsonEncode(_normalizeRawResponse(resp, fallbackModel: model));

    final result = SimpleTextResult(
      fileName: 'answer.md',
      content: rawText,
      commitMessage: 'Generic assistant answer from Lyceum ($model)',
      rawJson: raw,
    );
    result.rawJson = raw;
    return result;
  }

  // ---------------------------------------------------------------------
  // Payload assembling
  // ---------------------------------------------------------------------

  Future<Map<String, dynamic>> _buildPayload({
    required String system,
    required String input,
    required List<ProjectFile>? projectFiles,
    required List<String>? contextSections,
    required List<ContextImage>? contextImages,
    required String? conversationHistoryJson,
    required Map<String, dynamic>? responseFormat,
  }) async {
    final parts = <Map<String, dynamic>>[];

    if (input.trim().isNotEmpty) {
      parts.add({'type': 'text', 'text': input.trim()});
    }

    if (projectFiles != null && projectFiles.isNotEmpty) {
      for (final file in projectFiles) {
        final usabilitySnippet = file.isReadOnly
            ? '### USER NOTE: THIS FILE ${file.filePath} IS READ ONLY! DO NOT OUTPUT CHANGES TO IT. ###\n\n'
            : '';
        parts.add({
          'type': 'text',
          'text':
              '###BEGINNING OF NEW FILE ### $usabilitySnippet### file name: ${file.filePath} ###\n\n ### file content: ###\n\n${file.content} ### END OF FILE ###',
        });
      }
    }

    if (contextSections != null && contextSections.isNotEmpty) {
      for (final section in contextSections) {
        if (section.trim().isNotEmpty) {
          parts.add({'type': 'text', 'text': section.trim()});
        }
      }
    }

    parts.addAll(await _imageParts(contextImages));

    if (parts.isEmpty) {
      parts.add({'type': 'text', 'text': '(Empty prompt)'});
    }

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': system},
      ..._historyMessages(ConversationParser.parseConversationHistory(conversationHistoryJson)),
      {'role': 'user', 'content': parts},
    ];

    final payload = <String, dynamic>{
      'model': model,
      'messages': messages,
      'max_tokens': maxOutputTokens,
      'temperature': 0.2,
      'stream': false,
    };

    if (responseFormat != null) {
      payload['response_format'] = responseFormat;
    }

    return payload;
  }

  Map<String, dynamic> _responseFormatFor(StructuredCallPart part) => {
        'type': 'json_schema',
        'json_schema': {
          'name': part.outputName,
          'description': part.outputDescription,
          'schema': _buildSchema(part.properties),
        },
      };

  static Map<String, dynamic> _buildSchema(List<JsonPropery> props) {
    final schemaProps = <String, dynamic>{};
    for (final p in props) {
      schemaProps[p.name] = p.toJson(compatibilityMode: true);
    }
    schemaProps['commit_message'] = StringPropery('commit_message').toJson();

    return {
      'type': 'object',
      'properties': schemaProps,
      'required': [...props.map((e) => e.name), 'commit_message'],
      'additionalProperties': false,
    };
  }

  List<Map<String, dynamic>> _historyMessages(List<Map<String, dynamic>>? history) {
    if (history == null || history.isEmpty) return const <Map<String, dynamic>>[];

    final total = history.length;
    var index = 1;
    final raw = <Map<String, dynamic>>[];

    for (final h in history) {
      final roleRaw = (h['role'] ?? 'user').toString().toLowerCase().trim();
      final role = (roleRaw == 'assistant' || roleRaw == 'model') ? 'assistant' : 'user';
      final text = _historyText(h['content']);
      if (text.isEmpty) continue;

      final timestamp = h['timestamp'] != null ? ' (timestamp: ${h['timestamp']})' : '';
      final prefix = role == 'user'
          ? '### ATTACHED USER PROMPT PART OF THE PAST CONVERSATIONS. THIS is (from oldest to newest) part $index of $total of the attached conversation history$timestamp ###\n\n'
          : '### ATTACHED AI ANSWER TO PART ${index - 1} of $total. THIS is (from oldest to newest) part $index of $total of the attached conversation history$timestamp ###\n\n';

      raw.add({'role': role, 'content': '$prefix$text'});
      index++;
    }

    final merged = <Map<String, dynamic>>[];
    for (final m in raw) {
      if (merged.isNotEmpty && merged.last['role'] == m['role']) {
        merged.last['content'] = '${merged.last['content']}\n\n${m['content']}';
      } else {
        merged.add(Map<String, dynamic>.from(m));
      }
    }

    if (merged.isNotEmpty && merged.first['role'] == 'assistant') {
      merged.insert(0, {'role': 'user', 'content': '(Empty user context)'});
    }

    return merged;
  }

  static String _historyText(dynamic content) {
    if (content is String) return content.trim();
    if (content is Map) return (content['text'] ?? '').toString().trim();
    if (content is List) {
      final sb = StringBuffer();
      for (final item in content) {
        final t = item is String ? item.trim() : (item is Map ? (item['text'] ?? '').toString().trim() : '');
        if (t.isEmpty) continue;
        if (sb.isNotEmpty) sb.writeln();
        sb.write(t);
      }
      return sb.toString().trim();
    }
    return '';
  }

  Future<List<Map<String, dynamic>>> _imageParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return const <Map<String, dynamic>>[];

    final parts = <Map<String, dynamic>>[];
    final limit = contextImages.length > kMaxContextImages ? kMaxContextImages : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];
      String? b64 = img.base64;

      if (b64 == null) {
        try {
          final file = File(img.path);
          if (await file.exists()) {
            b64 = base64Encode(await file.readAsBytes());
          } else {
            continue;
          }
        } catch (_) {
          continue;
        }
      }

      if (b64 != null) {
        parts.add({'type': 'text', 'text': 'Context image: ${img.description}'});
        parts.add({
          'type': 'image_url',
          'image_url': {'url': _asDataUrl(b64, img.mimeType)},
        });
      }
    }

    return parts;
  }

  static String _asDataUrl(String b64, String mime) {
    final t = b64.trim();
    if (t.startsWith('data:') || t.startsWith('http://') || t.startsWith('https://')) return t;
    return 'data:$mime;base64,$t';
  }

  // ---------------------------------------------------------------------
  // HTTP transport & parsing
  // ---------------------------------------------------------------------

  Future<Map<String, dynamic>> _post(Map<String, dynamic> payload) async {
    if (useStreaming) {
      return ChatCompletionsStream.post(
        client: _http,
        uri: _chatCompletionsUri,
        headers: {'Authorization': 'Bearer $apiKey', 'Content-Type': 'application/json'},
        payload: payload,
        totalTimeout: requestTimeout,
        providerLabel: 'Lyceum ($model)',
        detailsPrefix: 'LYCEUM',
        onHttpError: (status, body) => _throwOnHttpError(status, body, phase: 'request'),
      );
    }
    http.Response res;
    try {
      res = await _http
          .post(
            _chatCompletionsUri,
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(requestTimeout);
    } on TimeoutException {
      throw NetworkException(
        'Request timeout contacting Lyceum at $baseUrl. Please try again.',
        statusCode: 408,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'LYCEUM_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error contacting Lyceum at $baseUrl: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'LYCEUM_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error contacting Lyceum at $baseUrl: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'LYCEUM_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: 'request');

    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } catch (_) {
      decoded = null;
    }

    if (decoded is Map<String, dynamic>) return decoded;

    throw ResponseParseException(
      'Invalid JSON response from Lyceum endpoint',
      statusCode: res.statusCode,
      rawResponse: res.body,
      retryable: true,
      phase: 'response_parse',
      detailsCode: 'LYCEUM_INVALID_JSON_RESPONSE',
    );
  }

  void _throwOnHttpError(int statusCode, String body, {required String phase}) {
    final msg = _safeError(body);

    if (statusCode == 401 || statusCode == 403) {
      throw UnauthorizedException(msg, rawResponse: body, phase: phase, detailsCode: 'LYCEUM_UNAUTHORIZED');
    }
    if (statusCode == 429) {
      throw RateLimitException(msg, rawResponse: body, phase: phase, detailsCode: 'LYCEUM_RATE_LIMIT');
    }
    if (statusCode == 400) {
      throw BadRequestException(msg, rawResponse: body, phase: phase, detailsCode: 'LYCEUM_BAD_REQUEST');
    }
    if (statusCode == 408) {
      throw UnexpectedResponseException(
        statusCode,
        msg,
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: true,
        phase: phase,
        detailsCode: 'LYCEUM_HTTP_408_TIMEOUT',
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
        detailsCode: 'LYCEUM_HTTP_${statusCode}_SERVER',
      );
    }
    if (statusCode < 200 || statusCode >= 300) {
      throw UnexpectedResponseException(
        statusCode,
        msg,
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: false,
        phase: phase,
        detailsCode: 'LYCEUM_HTTP_${statusCode}_CLIENT',
      );
    }
  }

  static String? _extractContentText(Map<String, dynamic> resp) {
    final choices = resp['choices'];
    if (choices is! List || choices.isEmpty) return null;
    final first = choices.first;
    if (first is! Map) return null;
    final message = first['message'];
    if (message is! Map) return null;

    final content = message['content'];
    if (content is String) return content;
    if (content is List) {
      final sb = StringBuffer();
      for (final part in content) {
        if (part is String) {
          sb.write(part);
        } else if (part is Map && part['text'] is String) {
          sb.write(part['text']);
        }
      }
      return sb.toString();
    }
    return null;
  }

  static Map<String, dynamic>? _extractJsonObject(String text) {
    var t = text.trim();

    final fence = RegExp(r'^```[A-Za-z0-9_-]*[ \t]*\r?\n?([\s\S]*?)\r?\n?```\s*$');
    final m = fence.firstMatch(t);
    if (m != null) t = (m.group(1) ?? '').trim();

    final start = t.indexOf('{');
    final end = t.lastIndexOf('}');
    if (start == -1 || end <= start) return null;

    try {
      final decoded = jsonDecode(t.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return null;
  }

  static Map<String, dynamic> _normalizeRawResponse(Map<String, dynamic> resp, {String? fallbackModel}) {
    final out = Map<String, dynamic>.from(resp);

    final usage = resp['usage'];
    if (usage is Map) {
      final u = Map<String, dynamic>.from(usage);
      if (!u.containsKey('input_tokens') && u.containsKey('prompt_tokens')) {
        u['input_tokens'] = u['prompt_tokens'];
      }
      if (!u.containsKey('output_tokens') && u.containsKey('completion_tokens')) {
        u['output_tokens'] = u['completion_tokens'];
      }
      out['usage'] = u;
    }

    final modelRaw = (out['model'] ?? '').toString().trim();
    if (modelRaw.isEmpty && (fallbackModel ?? '').trim().isNotEmpty) {
      out['model'] = fallbackModel!.trim();
    }

    return out;
  }

  ResponseParseException _parseFailure(String message, Map<String, dynamic> resp) {
    return ResponseParseException(
      message,
      statusCode: 200,
      rawResponse: jsonEncode(resp),
      retryable: true,
      phase: 'response_parse',
      detailsCode: 'LYCEUM_MISSING_STRUCTURED_JSON',
    );
  }

  static String _safeError(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map) {
        final err = j['error'];
        if (err is Map) {
          final msg = err['message']?.toString();
          if (msg != null && msg.isNotEmpty) return msg;
        }
        if (err is String && err.isNotEmpty) return err;
        final msg = j['message']?.toString();
        if (msg != null && msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return body;
  }
}
