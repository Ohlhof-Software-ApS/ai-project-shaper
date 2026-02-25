import 'dart:convert';

import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_image_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_input_normalizer.dart';
import '../../utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';

import 'dart:io';

class GeminiDataSource extends AiDataSource {
  /// [apiClient] is injectable for tests so outgoing payloads can be captured
  /// without making real network calls.
  ///
  /// Backward-compatible behavior is preserved: if [apiClient] is not provided,
  /// a regular [GeminiApiClient] is created internally from [apiKey].
  GeminiDataSource({
    required this.apiKey,
    String model = 'gemini-3.1-pro-preview',
    GeminiApiClient? apiClient,
  })  : _client = apiClient ?? GeminiApiClient(apiKey: apiKey),
        _model = model;

  final String apiKey;
  final GeminiApiClient _client;
  final String _model;

  String get _addIns => ProjectConfigProvider.currentAdditional;

  Future<List<Map<String, dynamic>>> _buildContextParts(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) {
      return List<Map<String, dynamic>>.empty(growable: true);
    }
    final parts = List<Map<String, dynamic>>.empty(growable: true);

    final limit = contextImages.length > 20 ? 20 : contextImages.length;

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
        parts.add(GeminiRequestPayload.textPart(
            'Context information about the next image: ${img.description}'));
        parts.add(GeminiRequestPayload.inlineImagePart(base64: b64, mimeType: img.mimeType));
      }
    }
    return parts;
  }

  _GeminiStructuredPayloadContext _buildStructuredPayloadContext(
    ProjectSnapshotContext? projectSnapshotContext, {
    String? conversationHistoryJson,
  }) {
    final history = _parseConversationHistoryMessages(conversationHistoryJson);

    if (projectSnapshotContext == null) {
      return _GeminiStructuredPayloadContext(conversationHistory: history);
    }

    final files = (projectSnapshotContext.coreFiles != null &&
            projectSnapshotContext.coreFiles!.isNotEmpty)
        ? List<ProjectFile>.from(projectSnapshotContext.coreFiles!)
        : null;

    final sections = <String>[];

    final note = projectSnapshotContext.note?.trim() ?? '';
    if (note.isNotEmpty) {
      sections.add('## PROJECT SNAPSHOT NOTE\n$note');
    }

    final tests = projectSnapshotContext.testsSnapshot?.trim() ?? '';
    if (tests.isNotEmpty) {
      sections.add('## TESTS SNAPSHOT\n$tests');
    }

    final assets = projectSnapshotContext.assetsSnapshot?.trim() ?? '';
    if (assets.isNotEmpty) {
      sections.add('## ASSETS LIST\n$assets');
    }

    final coreSnapshot = projectSnapshotContext.coreSnapshot?.trim() ?? '';
    if ((files == null || files.isEmpty) && coreSnapshot.isNotEmpty) {
      sections.add('## PROJECT SNAPSHOT\n$coreSnapshot');
    }

    return _GeminiStructuredPayloadContext(
      projectFiles: files,
      contextSections: sections.isEmpty ? null : sections,
      conversationHistory: history,
    );
  }

  List<Map<String, dynamic>>? _parseConversationHistoryMessages(String? conversationHistoryJson) {
    if (conversationHistoryJson == null || conversationHistoryJson.trim().isEmpty) return null;
    try {
      final parsedHistory = jsonDecode(conversationHistoryJson);
      if (parsedHistory is! List) return null;

      final out = <Map<String, dynamic>>[];
      for (final msg in parsedHistory) {
        final map = msg is Map ? Map<String, dynamic>.from(msg as Map) : <String, dynamic>{};
        final label = (map['label'] ?? '').toString().toLowerCase();
        final isAi = label.contains('ai') || label.contains('assistant');
        final contentText = (map['content'] ?? '').toString();
        if (contentText.trim().isEmpty) continue;

        out.add({
          'role': isAi ? 'assistant' : 'user',
          'content': [
            {
              'type': 'input_text',
              'text': contentText,
            }
          ],
        });
      }

      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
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

  @override
  Future<CodeUpdateResult> continueCode(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.continueCoding(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeUpdateResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages}) =>
      continueCode(prompt, contextImages: contextImages);

  @override
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages}) =>
      continueCode(input, contextImages: contextImages);

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeAllInOneGame(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeUpdateResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeAllInOneWeb(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeUpdateResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodeResult> codeFunctionality(String prompt, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeFunctionalityInOneFile(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: prompt,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodeResult> codeUi(String prompt, {List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.codeUiInOneFile(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: prompt,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.evaluateCurrentState(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeEvaluationResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> planImplementation(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
    String? conversationHistoryJson,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.createImplementationPlan(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(
      normalized.projectSnapshotContext,
      conversationHistoryJson: conversationHistoryJson,
    );

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> reviewImplementation({
    required String input,
    required String acceptanceCriteria,
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.reviewImplementation(_addIns, acceptanceCriteria);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> reviewTests(
    String input,
    String qaInstructions, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.reviewTests(_addIns, qaInstructions);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodeUpdateResult> implementTests(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.implementTests(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeUpdateResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<ScreenshotReviewResult> reviewScreenshot(String base64Image, String contextArgs) async {
    final (instr, props) = GeminiPayloads.reviewScreenshot(_addIns, contextArgs);
    final imagePart = GeminiRequestPayload.inlineImagePart(base64: base64Image, mimeType: 'image/png');
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: 'Review the attached screenshot.',
      properties: props,
      extraParts: [imagePart],
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = ScreenshotReviewResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    return result.copyWith(originalImageBase64: base64Image, rawJson: jsonEncode(resp));
  }

  @override
  Future<SimpleTextResult> summarizeQa(String executionLog, {String? desiredFileName}) async {
    final (instr, props) = GeminiPayloads.summarizeQa(_addIns, desiredFileName: desiredFileName);
    final payload = GeminiRequestPayload(instructions: instr, inputText: executionLog, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<SimpleTextResult> summarizeQaUpdate(String updateLog, {String? desiredFileName}) async {
    final (instr, props) = GeminiPayloads.summarizeQaUpdate(_addIns, desiredFileName: desiredFileName);
    final payload = GeminiRequestPayload(instructions: instr, inputText: updateLog, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> planQaUpdates(
    String input,
    String qaInstructions, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.planQaUpdates(_addIns, qaInstructions);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<CodePlanResult> reviewTestImplementation(
    String input,
    String acceptanceCriteria, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.reviewTestImplementation(_addIns, acceptanceCriteria);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<Rating> rateInput(String prompt, {List<ContextImage>? contextImages}) async {
    final instr =
        'You are a precise advisor. Rate clarity/readiness of the project description and provide concise feedback and questions. Keep outputs actionable and within limits.';
    final props = <JsonPropery>[
      NumberPropery('score', minimum: 0.0, maximum: 10.0),
      StringPropery('reasoning'),
      ArrayPropery('feedback', itemsType: JsonPropertyType.string),
      ArrayPropery('questions', itemsType: JsonPropertyType.string),
    ];
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: prompt,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary(
      {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages}) async {
    final openAiCompat = CreateSummaryRequestPayload(
        input: _mergeSummaryInput(newPrompt: newPrompt, existingSummary: existingSummary));
    final props = openAiCompat.properties;
    final instr = openAiCompat.instructions;
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: openAiCompat.input,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    return Summary.fromJson(jsonOut);
  }

  String _mergeSummaryInput({required String newPrompt, String? existingSummary}) {
    if ((existingSummary ?? '').trim().isEmpty) return newPrompt.trim();
    return 'Existing summary (context, may be outdated):\n$existingSummary\n\nNew user prompt to integrate and improve upon:\n$newPrompt';
  }

  @override
  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages}) async {
    final instr =
        'Act as a creative product researcher. List inspiring, diverse app/product examples or patterns. Keep each item specific and concise.';
    final props = <JsonPropery>[
      ArrayPropery('ideas', itemsType: JsonPropertyType.string, itemsMaxLength: 300),
    ];
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: description,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final list =
        (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList(growable: false) ?? const <String>[];
    return list;
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork(
      {required String input, String? context, List<ContextImage>? contextImages}) async {
    final (instr, props) = GeminiPayloads.imagineArtwork();
    final merged = _mergeImagineInput(input: input, context: context);
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: merged,
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = ArtworkDescriptionResult.fromJson(jsonOut);
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input,
      required String artworkPresetInstructions,
      List<ContextImage>? contextImages}) async {
    final openAiCompat = CreateBfArtworkPromptRequestPayload(
        input: input, artworkPresetInstructions: artworkPresetInstructions);
    final instr = openAiCompat.instructions;
    final props = openAiCompat.properties;
    final extraParts = await _buildContextParts(contextImages);
    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: '$input\n\nPreset/Context:\n$artworkPresetInstructions',
      properties: props,
      extraParts: extraParts,
    );
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = ArtworkPromptResult.fromJson(jsonOut);
    result.rawJson = jsonEncode(resp);
    return result;
  }

  String _mergeImagineInput({required String input, String? context}) {
    final i = input.trim();
    final c = (context ?? '').trim();
    if (c.isEmpty) return i;
    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  @override
  Future<ImageRatingResult> rateImage(
      {required String imageBase64, required String requirements, List<ContextImage>? contextImages}) async {
    final payload = GeminiImagePayloads.rateImage(base64: imageBase64, requirements: requirements);
    final contextParts = await _buildContextParts(contextImages);
    if (contextParts.isNotEmpty) {
      payload.extraParts.insertAll(0, contextParts);
    }
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = ImageRatingResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<ImageResult> createImage(
    String input, {
    int n = 3,
    String background = 'auto',
    List<ContextImage>? contextImages,
    ImageGenerationAspectRatio aspectRatio = ImageGenerationAspectRatio.square,
  }) async {
    final extraParts = await _buildContextParts(contextImages);

    final List<Map<String, dynamic>> contentParts = [
      ...extraParts,
      {'text': input}
    ];

    final payload = {
      'contents': [
        {'parts': contentParts}
      ],
      'generationConfig': {
        'candidateCount': 1,
        'imageConfig': {'aspectRatio': aspectRatioToString(aspectRatio), 'imageSize': '2K'}
      }
    };

    final resp = await _client.generateContent(
      model: 'gemini-3-pro-image-preview',
      payload: payload,
    );

    final candidates = resp['candidates'];

    if (candidates is! List) {
      if (resp['promptFeedback'] != null) {
        throw UnexpectedResponseException(400, 'Image generation blocked: ${resp['promptFeedback']}');
      }
      throw UnexpectedResponseException(200, 'Image response missing candidates array');
    }

    final List<String> b64s = [];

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
      throw UnexpectedResponseException(200, 'No images found in response');
    }

    final result = ImageResult.fromBase64List(b64s, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  String aspectRatioToString(ImageGenerationAspectRatio aspectRatio) {
    switch (aspectRatio) {
      case ImageGenerationAspectRatio.square:
        return '1:1';
      case ImageGenerationAspectRatio.landscape:
        return '16:9';
      case ImageGenerationAspectRatio.portrait:
        return '9:16';
    }
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages}) async {
    return _generateMultimodal(prompt, imagePromptBase64);
  }

  @override
  Future<ImageResult> updateImage(
      {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages}) async {
    return _generateMultimodal(prompt, imagePromptBase64);
  }

  Future<ImageResult> _generateMultimodal(String prompt, String base64Image) async {
    String cleanBase64 = base64Image;
    String mimeType = 'image/jpeg';

    if (base64Image.contains(',') && base64Image.contains(';base64')) {
      final parts = base64Image.split(',');
      cleanBase64 = parts.last;
      final header = parts.first;
      if (header.contains(':') && header.contains(';')) {
        mimeType = header.split(':')[1].split(';')[0];
      }
    }

    final payload = {
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inlineData': {'mimeType': mimeType, 'data': cleanBase64}
            }
          ]
        }
      ],
      'generationConfig': {
        'candidateCount': 1,
      }
    };

    final resp = await _client.generateContent(
      model: 'gemini-3-pro-image-preview',
      payload: payload,
    );

    final candidates = resp['candidates'];

    if (candidates is! List) {
      if (resp['promptFeedback'] != null) {
        throw UnexpectedResponseException(400, 'Image generation blocked: ${resp['promptFeedback']}');
      }
      throw UnexpectedResponseException(200, 'Image response missing candidates array');
    }

    final List<String> b64s = [];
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
      throw UnexpectedResponseException(200, 'No images found in response');
    }

    final result = ImageResult.fromBase64List(b64s, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<SimpleTextResult> genericPrompt(
    String prompt, {
    List<ContextImage>? contextImages,
    bool useGoogleSearch = false,
    String? conversationHistoryJson,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final normalized = StructuredInputNormalizer.normalize(
      input: prompt,
      projectSnapshotContext: projectSnapshotContext,
    );

    final (instr, props) = GeminiPayloads.genericPrompt(_addIns);
    final extraParts = await _buildContextParts(contextImages);
    final structured = _buildStructuredPayloadContext(
      normalized.projectSnapshotContext,
      conversationHistoryJson: conversationHistoryJson,
    );

    final List<Map<String, dynamic>>? tools = useGoogleSearch
        ? [
            {'google_search': {}},
            {'url_context': {}}
          ]
        : null;

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: normalized.input,
      properties: props,
      extraParts: extraParts,
      tools: tools,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());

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
          for (var c in chunks) {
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

    final jsonOut = _requireJson(resp);

    final baseResult = SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    final result = SimpleTextResult(
        fileName: baseResult.fileName,
        content: baseResult.content + sourcesText,
        commitMessage: baseResult.commitMessage,
        rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }
}

class _GeminiStructuredPayloadContext {
  final List<ProjectFile>? projectFiles;
  final List<String>? contextSections;
  final List<Map<String, dynamic>>? conversationHistory;

  const _GeminiStructuredPayloadContext({
    this.projectFiles,
    this.contextSections,
    this.conversationHistory,
  });
}
