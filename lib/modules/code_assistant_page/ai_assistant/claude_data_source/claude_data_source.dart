import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/marketing_assistant_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/claude_data_source/claude_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/project_config.dart';

import 'claude_api_client.dart';
import 'claude_request_payload.dart';

class ClaudeDataSource extends AiDataSource {
  ClaudeDataSource({
    required this.projectRoot,
    required this.additionalInstructions,
    required this.apiKey,
    String model = 'claude-fable-5',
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

  Future<List<Map<String, dynamic>>> _buildContextParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return [];

    final parts = <Map<String, dynamic>>[];
    final limit = contextImages.length > 20 ? 20 : contextImages.length;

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

  @override
  Future<CodeUpdateResult> continueCode({
    List<ContextImage>? contextImages,
    required List<ProjectFile> projectFiles,
    List<String>? contextSections,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final scopes = _resolvePromptScopes(configSnapshot);
    final (instr, props) = ClaudePayloads.continueCoding(additionalInstructions, _scopeFoldersString(scopes));

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: '',
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: _withScopePolicyContextSection(contextSections, scopes),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = CodeUpdateResult.fromJson(_requireJson(resp), rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> planImplementation(
    String input, {
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    String? conversationHistoryJson,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final scopes = _resolvePromptScopes(configSnapshot);
    final (instr, props) = ClaudePayloads.createImplementationPlan(
      additionalInstructions,
      scopeFoldersStr: _scopeFoldersString(scopes),
      allowedExtensions: _unionAllowedExtensions(scopes),
    );

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: _withScopePolicyContextSection(contextSections, scopes),
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = CodePlanResult.fromJson(_requireJson(resp), rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> reviewImplementation({
    required String input,
    required String acceptanceCriteria,
    List<ContextImage>? contextImages,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    ProjectConfigSnapshot? configSnapshot,
  }) async {
    final scopes = _resolvePromptScopes(configSnapshot);
    final (instr, props) = ClaudePayloads.reviewImplementation(
      additionalIns: additionalInstructions,
      acceptanceCriteria: acceptanceCriteria,
      coreFolder: _scopeFoldersString(scopes),
      allowedExtensions: _unionAllowedExtensions(scopes),
    );

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
      projectFiles: projectFiles,
      contextSections: _withScopePolicyContextSection(contextSections, scopes),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = CodePlanResult.fromJson(_requireJson(resp), rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<ImageResult> createImage(
    String input, {
    int n = 1,
    String background = 'auto',
    String? aspectRatio,
    String? resolution,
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
    final (instr, props) = ClaudePayloads.imagineArtwork();
    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = ArtworkDescriptionResult.fromJson(_requireJson(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<SimpleTextResult> genericPrompt(
    String prompt, {
    List<ContextImage>? contextImages,
    bool useGoogleSearch = false,
    String? conversationHistoryJson,
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
  }) async {
    final (instr, props) = ClaudePayloads.genericPrompt(additionalInstructions);

    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: '### THE CURRENT USER PROMPT ###\n$prompt\n### END CURRENT USER PROMPT ###',
      properties: props,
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

  @override
  Future<MarketingAssistantResult> marketingAssistant(
    String prompt, {
    required List<ContextImage> contextImages,
  }) async {
    final (instr, props) = ClaudePayloads.marketingAssistant(additionalInstructions);
    final payload = ClaudeRequestPayload(
      instructions: instr,
      inputText: prompt,
      properties: props,
      model: _model,
      extraParts: await _buildContextParts(contextImages),
    );

    final resp = await _client.createMessage(payload: payload.toJson());
    final result = MarketingAssistantResult.fromJson(_requireJson(resp),
        contextImages: contextImages, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  // Same boilerplate scope parsing functions as OpenAI/Gemini implementations
  List<_ResolvedPromptScope> _resolvePromptScopes(ProjectConfigSnapshot? configSnapshot) {
    if (configSnapshot == null || configSnapshot.folderPolicies.isEmpty)
      throw ProjectConfigException('Missing scopes.');
    return configSnapshot.folderPolicies
        .map((p) => _ResolvedPromptScope(p.folderAbsPath, p.folderRelPath, p.effectiveAllowedFileExtensions))
        .toList();
  }

  String _scopeFoldersString(List<_ResolvedPromptScope> scopes) =>
      scopes.map((s) => "'${s.relPath.isEmpty ? '.' : s.relPath}'").join(', ');
  List<String> _unionAllowedExtensions(List<_ResolvedPromptScope> scopes) =>
      scopes.expand((s) => s.allowedExtensions).toSet().toList()..sort();
  List<String>? _withScopePolicyContextSection(List<String>? existing, List<_ResolvedPromptScope> scopes) {
    final section = '### SCOPES ###\n' +
        scopes.map((s) => '- ${s.relPath}: ${s.allowedExtensions.join(", ")}').join('\n');
    return [...?existing, section];
  }
}

class _ResolvedPromptScope {
  final String rawScopePath, relPath;
  final Set<String> allowedExtensions;
  const _ResolvedPromptScope(this.rawScopePath, this.relPath, this.allowedExtensions);
}
