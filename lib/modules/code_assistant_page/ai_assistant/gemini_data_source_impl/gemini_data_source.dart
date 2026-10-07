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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';

class GeminiDataSource extends AiDataSource {
  GeminiDataSource({
    required this.projectRoot,
    required this.additionalInstructions,
    required this.apiKey,
    String model = 'gemini-3.8-flash',
    String imageModel = 'gemini-3.1-flash-image',
    GeminiApiClient? apiClient,
  })  : _client = apiClient ?? GeminiApiClient(apiKey: apiKey),
        _model = model,
        _imageModel = imageModel;

  @override
  final String projectRoot;

  @override
  final String additionalInstructions;

  final String apiKey;
  final GeminiApiClient _client;
  final String _model;
  final String _imageModel;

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
    final payload = GeminiRequestPayload(
      instructions: part.systemInstructions,
      inputText: input,
      properties: part.properties,
      additionalInstructions: additionalInstructions,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    return StructuredCallResult(
      json: _requireJson(resp),
      rawResponseJson: jsonEncode(resp),
    );
  }

  // ---------------------------------------------------------------------
  // Images
  // ---------------------------------------------------------------------

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({
    required String input,
    List<ContextImage>? contextImages,
  }) async {
    final payload = GeminiRequestPayload(
      instructions: SharedInstructions.imagineArtwork,
      inputText: input.trim(),
      properties: SharedInstructions.imagineArtworkProperties(),
      extraParts: await _buildContextParts(contextImages),
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    final result = ArtworkDescriptionResult.fromJson(_requireJson(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  /// Gemini reads aspectRatio + imageSize from [options]; the OpenAI-only
  /// fields (model/quality/background/count) are ignored here.
  @override
  Future<ImageResult> createImage(
    String input, {
    ImageGenerationOptions options = const ImageGenerationOptions(),
    List<ContextImage>? contextImages,
  }) async {
    final extraParts = await _buildContextParts(contextImages);

    final contentParts = <Map<String, dynamic>>[
      ...extraParts,
      {'text': input},
    ];

    final payload = {
      'contents': [
        {'parts': contentParts}
      ],
      'generationConfig': {
        'candidateCount': 1,
        'imageConfig': {
          'aspectRatio': ImageAspectRatios.normalize(options.aspectRatio),
          'imageSize': ImageResolutions.normalize(options.resolution),
        }
      }
    };

    final resp = await _client.generateContent(
      model: _imageModel,
      payload: payload,
    );

    final candidates = resp['candidates'];

    if (candidates is! List) {
      if (resp['promptFeedback'] != null) {
        throw UnexpectedResponseException(
          400,
          'Image generation blocked: ${resp['promptFeedback']}',
        );
      }

      throw UnexpectedResponseException(
        200,
        'Image response missing candidates array',
      );
    }

    final b64s = <String>[];

    for (final candidate in candidates) {
      if (candidate is Map<String, dynamic>) {
        final content = candidate['content'];
        if (content != null && content['parts'] is List) {
          for (final part in content['parts']) {
            if (part['inlineData'] != null && part['inlineData']['data'] is String) {
              b64s.add(part['inlineData']['data']);
            }
          }
        }
      }
    }

    if (b64s.isEmpty) {
      throw UnexpectedResponseException(
        200,
        'No images found in response',
      );
    }

    final result = ImageResult.fromBase64List(
      b64s,
      rawJson: jsonEncode(resp),
    );
    result.rawJson = jsonEncode(resp);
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
    final extraParts = await _buildContextParts(contextImages);

    final tools = useGoogleSearch
        ? <Map<String, dynamic>>[
            {'google_search': {}},
            {'url_context': {}},
          ]
        : null;

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: '### THE CURRENT USER PROMPT from ${DateTime.now()} $prompt ###END OF CURRENT USER PROMPT',
      properties: SimpleTextResult.payloadProperties(),
      extraParts: extraParts,
      tools: tools,
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
      enforceJson: false,
    );

    final resp = await _client.generateContent(
      model: _model,
      payload: payload.toJson(),
    );

    String sourcesText = '';

    final candidates = resp['candidates'] as List?;
    if (candidates != null && candidates.isNotEmpty) {
      final candidate = candidates[0] as Map<String, dynamic>;
      final metadata = candidate['groundingMetadata'];

      if (metadata != null && metadata is Map<String, dynamic>) {
        final chunks = metadata['groundingChunks'] as List?;

        if (chunks != null && chunks.isNotEmpty) {
          final sb = StringBuffer();
          sb.writeln('\n\n## Sources');

          bool hasSources = false;

          for (final c in chunks) {
            if (c is Map && c['web'] != null) {
              final web = c['web'];
              final title = web['title']?.toString() ?? 'Source';
              final uri = web['uri']?.toString() ?? '#';

              sb.writeln('- [$title]($uri)');
              hasSources = true;
            }
          }

          if (hasSources) {
            sourcesText = sb.toString();
          }
        }
      }
    }

    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    SimpleTextResult baseResult;

    if (jsonOut != null && jsonOut.containsKey('content')) {
      baseResult = SimpleTextResult.fromJson(
        jsonOut,
        rawJson: jsonEncode(resp),
      );
    } else {
      final rawText = GeminiApiClient.extractRawText(resp) ?? '';

      baseResult = SimpleTextResult(
        fileName: 'answer.md',
        content: rawText,
        commitMessage: 'Generic assistant answer',
        rawJson: jsonEncode(resp),
      );
    }

    final result = SimpleTextResult(
      fileName: baseResult.fileName,
      content: baseResult.content + sourcesText,
      commitMessage: baseResult.commitMessage,
      rawJson: jsonEncode(resp),
    );

    result.rawJson = jsonEncode(resp);
    return result;
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> _buildContextParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) {
      return List<Map<String, dynamic>>.empty(growable: true);
    }

    final parts = List<Map<String, dynamic>>.empty(growable: true);
    final limit = contextImages.length > kMaxContextImages ? kMaxContextImages : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];
      String? b64 = img.base64;

      if (b64 == null) {
        try {
          final file = File(img.path);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            b64 = base64Encode(bytes);
          } else {
            print('Context image not found at ${img.path}');
            continue;
          }
        } catch (e) {
          print('Error reading context image at ${img.path}: $e');
          continue;
        }
      }

      if (b64 != null) {
        parts.add(
          GeminiRequestPayload.textPart(
            'Context information about the next image: ${img.description}',
          ),
        );
        parts.add(
          GeminiRequestPayload.inlineImagePart(
            base64: b64,
            mimeType: img.mimeType,
          ),
        );
      }
    }

    return parts;
  }

  Map<String, dynamic> _requireJson(Map<String, dynamic> resp) {
    final jsonOut = GeminiApiClient.extractFirstJson(resp);

    if (jsonOut == null) {
      throw UnexpectedResponseException(
        200,
        'Structured JSON not found in Gemini response.',
        rawResponse: jsonEncode(resp),
      );
    }

    return jsonOut;
  }
}
