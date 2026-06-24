import 'dart:convert';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';
import '../../utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/marketing_assistant_result.dart';

import 'dart:io';

class GeminiDataSource extends AiDataSource {
  /// [apiClient] is injectable for tests so outgoing payloads can be captured
  /// without making real network calls.
  ///
  /// Backward-compatible behavior is preserved: if [apiClient] is not provided,
  /// a regular [GeminiApiClient] is created internally from [apiKey].
  GeminiDataSource({
    required this.apiKey,
    // String model = 'gemini-3.5-flash',
    String model = 'gemini-3.1-pro-preview',
    GeminiApiClient? apiClient,
  })  : _client = apiClient ?? GeminiApiClient(apiKey: apiKey),
        _model = model;

  final String apiKey;
  final GeminiApiClient _client;
  final String _model;

  String get _addIns => ProjectConfigProvider.currentAdditional;

  String _toProjectRelativePath(String absolute, String root) {
    var p = absolute.replaceAll('\\', '/').trim();
    final r = root.replaceAll('\\', '/').trim();

    if (p.startsWith(r)) {
      p = p.substring(r.length);
      if (p.startsWith('/')) p = p.substring(1);
      return p;
    }
    return p;
  }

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
        parts.add(
            GeminiRequestPayload.textPart('Context information about the next image: ${img.description}'));
        parts.add(GeminiRequestPayload.inlineImagePart(base64: b64, mimeType: img.mimeType));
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

  @override
  Future<CodeUpdateResult> continueCode({
    List<ContextImage>? contextImages,
    required List<ProjectFile> projectFiles,
    List<String>? contextSections,
  }) async {
    final (instr, props) = GeminiPayloads.continueCoding(_addIns);
    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: '',
      properties: props,
      extraParts: extraParts,
      projectFiles: projectFiles,
      contextSections: contextSections,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodeUpdateResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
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
    List<String>? scopeFolderPaths,
  }) async {
    final root = currentGlobalEditorRootPath;
    final primaryScope = (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) ? scopeFolderPaths.first : null;
    final scopeFolderPathForConfig = ProjectConfigProvider.getCurrentScopeFolderPath(root) ?? primaryScope;

    String coreFolderStr = "'lib'";
    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      final rels = scopeFolderPaths.map((f) => "'${_toProjectRelativePath(f, root)}'").toList();
      coreFolderStr = rels.join(', ');
    } else {
      final coreFolder = await ProjectConfigProvider.getCoreProjectFolderPath(
        root,
        scopeFolderPath: scopeFolderPathForConfig,
      );
      coreFolderStr = "'${_toProjectRelativePath(coreFolder, root)}'";
    }

    final allowedFileExtensions = await ProjectConfigProvider.getAllowedFileExtensions(
      root,
      scopeFolderPath: scopeFolderPathForConfig,
    );

    final (instr, props) = GeminiPayloads.createImplementationPlan(
      _addIns,
      coreFolder: coreFolderStr,
      allowedExtensions: allowedFileExtensions,
    );
    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      extraParts: extraParts,
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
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
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
    List<String>? scopeFolderPaths,
  }) async {
    final root = currentGlobalEditorRootPath;
    final primaryScope = (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) ? scopeFolderPaths.first : null;
    final scopeFolderPathForConfig = ProjectConfigProvider.getCurrentScopeFolderPath(root) ?? primaryScope;

    String coreFolderStr = "'lib'";
    if (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) {
      final rels = scopeFolderPaths.map((f) => "'${_toProjectRelativePath(f, root)}'").toList();
      coreFolderStr = rels.join(', ');
    } else {
      final coreFolder = await ProjectConfigProvider.getCoreProjectFolderPath(
        root,
        scopeFolderPath: scopeFolderPathForConfig,
      );
      coreFolderStr = "'${_toProjectRelativePath(coreFolder, root)}'";
    }

    final allowedFileExtensions = await ProjectConfigProvider.getAllowedFileExtensions(
      root,
      scopeFolderPath: scopeFolderPathForConfig,
    );

    final (instr, props) = GeminiPayloads.reviewImplementation(
      additionalIns: _addIns,
      acceptanceCriteria: acceptanceCriteria,
      coreFolder: coreFolderStr,
      allowedExtensions: allowedFileExtensions,
    );
    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: input,
      properties: props,
      extraParts: extraParts,
      projectFiles: projectFiles,
      contextSections: contextSections,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = CodePlanResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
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

  String _mergeImagineInput({required String input, String? context}) {
    final i = input.trim();
    final c = (context ?? '').trim();
    if (c.isEmpty) return i;
    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  @override
  Future<ImageResult> createImage(
    String input, {
    int n = 3,
    String background = 'auto',
    List<ContextImage>? contextImages,
    String? aspectRatio,
    String? resolution,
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
        'imageConfig': {
          'aspectRatio': aspectRatio ?? '1:1', 
          'imageSize': resolution ?? '1K'
        }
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
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
  }) async {
    final (instr, props) = GeminiPayloads.genericPrompt(_addIns);
    final extraParts = await _buildContextParts(contextImages);

    final List<Map<String, dynamic>>? tools = useGoogleSearch
        ? [
            {'google_search': {}},
            {'url_context': {}}
          ]
        : null;

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: '### THE CURRENT USER PROMPT from ${DateTime.now()} $prompt ###END OF CURRENT USER PROMPT',
      properties: props,
      extraParts: extraParts,
      tools: tools,
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
      enforceJson: false,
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

    // NEW: Handle unstructured text fallback since enforceJson is false
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    SimpleTextResult baseResult;

    if (jsonOut != null && jsonOut.containsKey('content')) {
      print('{GEMINI PARSE GENERIC RESULT} CASE 1');
      baseResult = SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    } else {
      print('{GEMINI PARSE GENERIC RESULT} CASE 2');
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
        rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<MarketingAssistantResult> marketingAssistant(
    String prompt, {
    required List<ContextImage> contextImages,
  }) async {
    final (instr, props) = GeminiPayloads.marketingAssistant(_addIns);
    final extraParts = await _buildContextParts(contextImages);

    final payload = GeminiRequestPayload(
      instructions: instr,
      inputText: prompt,
      properties: props,
      extraParts: extraParts,
    );

    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = _requireJson(resp);
    final result = MarketingAssistantResult.fromJson(jsonOut, contextImages: contextImages, rawJson: jsonEncode(resp));
    result.rawJson = jsonEncode(resp);
    return result;
  }
}
//TODO 1) Add `projectRoot` and `additionalInstructions` as `final String` properties to the class and require them in the constructor. 2) Delete the `_addIns` getter. 3) Replace all uses of `currentGlobalEditorRootPath` in this file with `projectRoot`. 4) Replace all uses of `_addIns` with `additionalInstructions`. 5) In `planImplementation` and `reviewImplementation`, aggressively remove `ProjectConfigProvider.getCurrentScopeFolderPath(root)` as a fallback for missing scopes. Purely use the extracted `primaryScope` (derived from `scopeFolderPaths`) when calling `ProjectConfigProvider.getCoreProjectFolderPath(...)` and `ProjectConfigProvider.getAllowedFileExtensions(...)`.
