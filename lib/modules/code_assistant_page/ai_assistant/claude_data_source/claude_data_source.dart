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
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';

import 'claude_api_client.dart';
import 'claude_request_payload.dart';

class ClaudeDataSource extends AiDataSource {
  ClaudeDataSource({
    required this.projectRoot,
    required this.additionalInstructions,
    required this.apiKey,
    // String model = 'claude-fable-5-1',
    String model = 'claude-fable-5-2',
    ClaudeApiClient? apiClient,
  })  : _client = apiClient ?? ClaudeApiClient(apiKey: apiKey),
        _model = model;

  @override
  final String projectRoot;

  @override
  final String additionalInstructions;

  final String apiKey;
  final ClaudeApiClient _client;
  final String _model;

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
    final payload = ClaudeRequestPayload(
      instructions: part.systemInstructions,
      inputText: input,
      properties: part.properties,
      model: _model,
      additionalInstructions: additionalInstructions,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
    );

    final resp = await _client.createMessage(payload: payload.toJson());

    return StructuredCallResult(
      json: _requireJson(resp),
      rawResponseJson: jsonEncode(resp),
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
    // Anthropic API strictly does not generate images; only reads them.
    throw UnsupportedError('Claude API is multimodal input only. It cannot generate output images. '
        'Please switch to Gemini or OpenAI in your Image Provider settings.');
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({
    required String input,
    List<ContextImage>? contextImages,
  }) async {
    final payload = ClaudeRequestPayload(
      instructions: SharedInstructions.imagineArtwork,
      inputText: input,
      properties: SharedInstructions.imagineArtworkProperties(),
      model: _model,
      extraParts: await _buildContextParts(contextImages),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = ArtworkDescriptionResult.fromJson(_requireJson(resp));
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

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: '### THE CURRENT USER PROMPT ###\n$prompt\n### END CURRENT USER PROMPT ###',
      properties: SimpleTextResult.payloadProperties(),
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
      enforceJson: false,
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final rawText = ClaudeApiClient.extractRawText(resp) ?? '';

    final result = SimpleTextResult(
      fileName: 'answer.md',
      content: rawText,
      commitMessage: 'Generic assistant answer',
      rawJson: jsonEncode(resp),
    );
    result.rawJson = jsonEncode(resp);
    return result;
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> _buildContextParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return [];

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
          }
        } catch (_) {
          continue;
        }
      }

      if (b64 != null) {
        parts.add({'type': 'text', 'text': 'Context image: ${img.description}'});
        parts.add(ClaudeRequestPayload.inlineImagePart(base64: b64, mimeType: img.mimeType));
      }
    }
    return parts;
  }

  Map<String, dynamic> _requireJson(Map<String, dynamic> resp) {
    final jsonOut = ClaudeApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(
        200,
        'Structured JSON not found in Claude response.',
        rawResponse: jsonEncode(resp),
      );
    }
    return jsonOut;
  }
}
