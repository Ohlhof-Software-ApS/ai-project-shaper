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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';
import 'package:http/http.dart' as http;

/// Micro Shaper v2: the OpenAI-compatible provider slot (chat-completions
/// dialect as spoken by Nebius, Scaleway, vLLM and similar EU open-weight
/// endpoints).
///
/// - POST `{baseUrl}/chat/completions`, `Authorization: Bearer`.
/// - system = instructions + commit_message sentence + additional instructions
///   (same wording as the Claude/Gemini payloads), user = text parts in the
///   EXACT file-marker format of `ClaudeRequestPayload`, images as data URLs.
/// - `response_format: json_schema` built from the part's properties in
///   compatibility mode + `commit_message`.
/// - The raw response is normalised (`usage.prompt_tokens` → `input_tokens`,
///   `completion_tokens` → `output_tokens`, `model` kept) so
///   `StructuredCallUsage.fromRawResponse` and the cost chips work unchanged.
/// - Errors map to the v1 exception classes; images are unsupported.
class OpenAiCompatibleDataSource extends AiDataSource {
  OpenAiCompatibleDataSource({
    required this.projectRoot,
    required this.additionalInstructions,
    required String baseUrl,
    required this.apiKey,
    required this.model,
    this.maxOutputTokens,
    this.requestTimeout = const Duration(minutes: 60),
    http.Client? httpClient,
  })  : baseUrl = normalizeBaseUrl(baseUrl),
        _http = httpClient ?? http.Client();

  static const int kDefaultMaxTokens = 32000;
  static const double kTemperature = 0.2;

  @override
  final String projectRoot;

  @override
  final String additionalInstructions;

  /// Endpoint root without trailing slash, e.g. `https://host/v1`.
  final String baseUrl;
  final String apiKey;
  final String model;
  final int? maxOutputTokens;
  final Duration requestTimeout;
  final http.Client _http;

  Uri get chatCompletionsUri => Uri.parse('$baseUrl/chat/completions');

  /// Trims, drops trailing slashes and a pasted `/chat/completions` suffix.
  static String normalizeBaseUrl(String raw) {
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
    _requireBaseUrl();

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
      responseFormat: responseFormatFor(part),
    );

    final resp = await _post(payload);
    final text = extractContentText(resp);
    if (text == null || text.trim().isEmpty) {
      throw _parseFailure('Empty assistant content in OpenAI-compatible response.', resp);
    }

    final json = extractJsonObject(text);
    if (json == null) {
      throw _parseFailure('Structured JSON not found in OpenAI-compatible response.', resp);
    }

    return StructuredCallResult(
      json: json,
      rawResponseJson: jsonEncode(normalizeRawResponse(resp, fallbackModel: model)),
    );
  }

  /// The `response_format` for [part]: property schemas in compatibility
  /// mode + `commit_message`, `additionalProperties: false`.
  static Map<String, dynamic> responseFormatFor(StructuredCallPart part) => {
        'type': 'json_schema',
        'json_schema': {
          'name': part.outputName,
          'description': part.outputDescription,
          'schema': buildSchema(part.properties),
        },
      };

  static Map<String, dynamic> buildSchema(List<JsonPropery> props) {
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

  // ---------------------------------------------------------------------
  // Images (unsupported)
  // ---------------------------------------------------------------------

  @override
  Future<ImageResult> createImage(
    String input, {
    ImageGenerationOptions options = const ImageGenerationOptions(),
    List<ContextImage>? contextImages,
  }) async {
    throw UnsupportedError(
        'The OpenAI-compatible provider is text-only. Route image jobs to Gemini or OpenAI.');
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({
    required String input,
    List<ContextImage>? contextImages,
  }) async {
    throw UnsupportedError(
        'The OpenAI-compatible provider is text-only. Route the artwork pipeline to Gemini or OpenAI.');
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
    _requireBaseUrl();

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
    final rawText = (extractContentText(resp) ?? '').trim();
    final raw = jsonEncode(normalizeRawResponse(resp, fallbackModel: model));

    final result = SimpleTextResult(
      fileName: 'answer.md',
      content: rawText,
      commitMessage: 'Generic assistant answer',
      rawJson: raw,
    );
    result.rawJson = raw;
    return result;
  }

  // ---------------------------------------------------------------------
  // Payload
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
        parts.add({'type': 'text', 'text': formatProjectFile(file)});
      }
    }

    if (contextSections != null && contextSections.isNotEmpty) {
      for (final section in contextSections) {
        if (section.trim().isNotEmpty) parts.add({'type': 'text', 'text': section.trim()});
      }
    }

    parts.addAll(await _imageParts(contextImages));

    if (parts.isEmpty) {
      parts.add({'type': 'text', 'text': '(Empty prompt)'});
    }

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': system},
      ...historyMessages(ConversationParser.parseConversationHistory(conversationHistoryJson)),
      {'role': 'user', 'content': parts},
    ];

    final payload = <String, dynamic>{
      'model': model,
      'messages': messages,
      'max_tokens': maxOutputTokens ?? kDefaultMaxTokens,
      'temperature': kTemperature,
      'stream': false,
    };
    if (responseFormat != null) payload['response_format'] = responseFormat;
    return payload;
  }

  /// One project file in the EXACT marker format of `ClaudeRequestPayload`.
  static String formatProjectFile(ProjectFile file) {
    final usabilitySnippet = file.isReadOnly
        ? '### USER NOTE: THIS FILE ${file.filePath} IS READ ONLY! DO NOT OUTPUT CHANGES TO IT. ###\n\n'
        : '';
    return '###BEGINNING OF NEW FILE ### $usabilitySnippet### file name: ${file.filePath} ###\n\n ### file content: ###\n\n${file.content} ### END OF FILE ###';
  }

  /// Conversation history → alternating user/assistant text messages (same
  /// part-n-of-m labelling as the v1 payloads, consecutive same roles merged).
  static List<Map<String, dynamic>> historyMessages(List<Map<String, dynamic>>? history) {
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
            print('Context image not found at ${img.path}');
            continue;
          }
        } catch (e) {
          print('Error reading context image at ${img.path}: $e');
          continue;
        }
      }

      parts.add({'type': 'text', 'text': 'Context image: ${img.description}'});
      parts.add({
        'type': 'image_url',
        'image_url': {'url': _asDataUrl(b64, img.mimeType)},
      });
    }

    return parts;
  }

  static String _asDataUrl(String b64, String mime) {
    final t = b64.trim();
    if (t.startsWith('data:') || t.startsWith('http://') || t.startsWith('https://')) return t;
    return 'data:$mime;base64,$t';
  }

  // ---------------------------------------------------------------------
  // Response parsing
  // ---------------------------------------------------------------------

  /// `choices[0].message.content` as text (string or text-part list); null
  /// when absent.
  static String? extractContentText(Map<String, dynamic> resp) {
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

  /// The first JSON object inside [text]: ```json fences stripped, first `{`
  /// to last `}` decoded; null when nothing decodes to an object.
  static Map<String, dynamic>? extractJsonObject(String text) {
    var t = text.trim();

    final fence = RegExp(r'^```[A-Za-z0-9_-]*[ \t]*\r?\n?([\s\S]*?)\r?\n?```\s*$');
    final m = fence.firstMatch(t);
    if (m != null) t = (m.group(1) ?? '').trim();

    final start = t.indexOf('{');
    final end = t.lastIndexOf('}');
    if (start == -1 || end <= start) return null;

    try {
      final decoded = jsonDecode(t.substring(start, end + 1));
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  /// Copies `usage.prompt_tokens` → `usage.input_tokens` and
  /// `usage.completion_tokens` → `usage.output_tokens` (existing keys win),
  /// fills a missing `model` with [fallbackModel].
  static Map<String, dynamic> normalizeRawResponse(Map<String, dynamic> resp, {String? fallbackModel}) {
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

  // ---------------------------------------------------------------------
  // Transport
  // ---------------------------------------------------------------------

  void _requireBaseUrl() {
    if (baseUrl.isEmpty) {
      throw BadRequestException(
        'OpenAI-compatible base URL is empty — set openaiCompatible.baseUrl in v2_routing.json.',
        detailsCode: 'OPENAI_COMPAT_NO_BASE_URL',
      );
    }
  }

  Future<Map<String, dynamic>> _post(Map<String, dynamic> payload) async {
    http.Response res;
    try {
      res = await _http
          .post(
            chatCompletionsUri,
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(requestTimeout);
    } on TimeoutException {
      throw NetworkException(
        'Request timeout contacting the OpenAI-compatible endpoint at $baseUrl. Please try again.',
        statusCode: 408,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_COMPAT_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error contacting the OpenAI-compatible endpoint at $baseUrl: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_COMPAT_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error contacting the OpenAI-compatible endpoint at $baseUrl: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_COMPAT_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: 'request');

    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } catch (_) {
      decoded = null;
    }

    if (decoded is Map) return Map<String, dynamic>.from(decoded);

    throw ResponseParseException(
      'Invalid JSON response from the OpenAI-compatible endpoint',
      statusCode: res.statusCode,
      rawResponse: res.body,
      retryable: true,
      phase: 'response_parse',
      detailsCode: 'OPENAI_COMPAT_INVALID_JSON_RESPONSE',
    );
  }

  void _throwOnHttpError(int statusCode, String body, {required String phase}) {
    final msg = _safeError(body);

    if (statusCode == 401 || statusCode == 403) {
      throw UnauthorizedException(msg,
          rawResponse: body, phase: phase, detailsCode: 'OPENAI_COMPAT_UNAUTHORIZED');
    }
    if (statusCode == 429) {
      throw RateLimitException(msg, rawResponse: body, phase: phase, detailsCode: 'OPENAI_COMPAT_RATE_LIMIT');
    }
    if (statusCode == 400) {
      throw BadRequestException(msg,
          rawResponse: body, phase: phase, detailsCode: 'OPENAI_COMPAT_BAD_REQUEST');
    }
    if (statusCode == 408) {
      throw UnexpectedResponseException(
        statusCode,
        msg,
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: true,
        phase: phase,
        detailsCode: 'OPENAI_COMPAT_HTTP_408_TIMEOUT',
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
        detailsCode: 'OPENAI_COMPAT_HTTP_${statusCode}_SERVER',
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
        detailsCode: 'OPENAI_COMPAT_HTTP_${statusCode}_CLIENT',
      );
    }
  }

  ResponseParseException _parseFailure(String message, Map<String, dynamic> resp) {
    return ResponseParseException(
      message,
      statusCode: 200,
      rawResponse: jsonEncode(resp),
      retryable: true,
      phase: 'response_parse',
      detailsCode: 'OPENAI_COMPAT_MISSING_STRUCTURED_JSON',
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
