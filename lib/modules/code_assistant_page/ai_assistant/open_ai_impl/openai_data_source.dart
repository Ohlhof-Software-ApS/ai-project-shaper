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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_image_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/rate_image_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_snapshot_context.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_input_normalizer.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';

import 'dart:io';

class OpenAiDataSource implements AiDataSource {
  final String apiKey;
  final http.Client _http;
  final Uri _defaultEndpoint;

  OpenAiDataSource(
      {required this.apiKey, http.Client? httpClient, String baseUrl = 'https://api.openai.com/v1/responses'})
      : _http = httpClient ?? http.Client(),
        _defaultEndpoint = Uri.parse(baseUrl);

  String get _addIns => ProjectConfigProvider.currentAdditional;

  /// Helper to convert context images into OpenAI-compatible "input_image" parts.
  Future<List<Map<String, dynamic>>> _loadContextImagesAsOpenAiParts(
      List<ContextImage>? contextImages) async {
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
        final dataUrl = _asDataUrl(b64, img.mimeType);
        parts.add({
          'type': 'input_image',
          'image_url': dataUrl,
        });
      }
    }
    return parts;
  }

  Future<List<String>> contextImagesToPathList(List<ContextImage>? contextImages) async {
    if (contextImages == null || contextImages.isEmpty) return [];
    final parts = List<String>.empty(growable: true);

    final limit = contextImages.length > 20 ? 20 : contextImages.length;

    for (var i = 0; i < limit; i++) {
      final img = contextImages[i];
      parts.add(img.path);
    }
    return parts;
  }

  String _asDataUrl(String b64, String mime) {
    final trimmed = b64.trim();
    if (trimmed.startsWith('data:') || trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'data:$mime;base64,$trimmed';
  }

  UnexpectedResponseException _jsonMissing(Map<String, dynamic> resp, {String? message}) {
    return UnexpectedResponseException(
      200,
      message ?? 'Structured JSON not found in response.',
      rawResponse: jsonEncode(resp),
    );
  }

  _StructuredPayloadContext _buildStructuredPayloadContext(ProjectSnapshotContext? snapshotContext) {
    if (snapshotContext == null) return const _StructuredPayloadContext.empty();

    final files = (snapshotContext.coreFiles != null && snapshotContext.coreFiles!.isNotEmpty)
        ? List<ProjectFile>.from(snapshotContext.coreFiles!)
        : null;

    final sections = <String>[];

    final note = snapshotContext.note?.trim() ?? '';
    if (note.isNotEmpty) {
      sections.add('## PROJECT SNAPSHOT NOTE\n$note');
    }

    final tests = snapshotContext.testsSnapshot?.trim() ?? '';
    if (tests.isNotEmpty) {
      sections.add('## TESTS SNAPSHOT\n$tests');
    }

    final assets = snapshotContext.assetsSnapshot?.trim() ?? '';
    if (assets.isNotEmpty) {
      sections.add('## ASSETS LIST\n$assets');
    }

    final coreSnapshot = snapshotContext.coreSnapshot?.trim() ?? '';
    if ((files == null || files.isEmpty) && coreSnapshot.isNotEmpty) {
      sections.add('## PROJECT SNAPSHOT\n$coreSnapshot');
    }

    return _StructuredPayloadContext(
      projectFiles: files,
      contextSections: sections.isEmpty ? null : sections,
    );
  }

  List<Map<String, dynamic>>? _parseConversationHistoryMessages(String? conversationHistoryJson) {
    if (conversationHistoryJson == null || conversationHistoryJson.trim().isEmpty) return null;
    try {
      final parsedHistory = jsonDecode(conversationHistoryJson);
      if (parsedHistory is! List) return null;

      return parsedHistory.map<Map<String, dynamic>>((msg) {
        final map = msg is Map ? msg : <String, dynamic>{};
        final label = map['label']?.toString().toLowerCase() ?? '';
        final isAi = label.contains('ai');
        final contentText = map['content']?.toString() ?? '';
        return {
          'role': isAi ? 'assistant' : 'user',
          'content': [
            {
              'type': isAi ? 'output_text' : 'input_text',
              'text': contentText,
            }
          ],
        };
      }).toList(growable: false);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Rating> rateInput(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final resp = await _post(RateInputRequestPayload(input: input, images: parts));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary(
      {required String newPrompt, String? existingSummary, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CreateSummaryRequestPayload(
        input: _mergeSummaryInput(newPrompt: newPrompt, existingSummary: existingSummary), images: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    return Summary.fromJson(jsonOut);
  }

  @override
  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final resp = await _post(SearchInspirationRequestPayload(input: description, images: parts));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    return (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList(growable: false) ?? const <String>[];
  }

  @override
  Future<CodeResult> codeUi(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CodeUiInOneFileRequestPayload(input: input, images: parts);
    return _executePayload<CodeResult>(payload, CodeResult.fromJson);
  }

  @override
  Future<CodeResult> codeFunctionality(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CodeFunctionalityInOneFileRequestPayload(input: input, images: parts);
    return _executePayload<CodeResult>(payload, CodeResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = RefactorCodeRequestPayload(input: prompt, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = ContinueCodingRequestPayload(
      input: normalized.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CodeAllInOneRequestPayload(input: input, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        CodeAllInOneGameRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        CodeAllInOneWebRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  String _mergeSummaryInput({required String newPrompt, String? existingSummary}) {
    if ((existingSummary ?? '').trim().isEmpty) return newPrompt.trim();
    return 'Existing summary (context, may be outdated):\n$existingSummary\n\nNew user prompt to integrate and improve upon:\n$newPrompt';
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = EvaluateCurrentStateRequestPayload(
      input: normalized.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );
    return _executePayload<CodeEvaluationResult>(payload, CodeEvaluationResult.fromJson);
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);
    final history = _parseConversationHistoryMessages(conversationHistoryJson);

    final payload = CreateImplementationPlanRequestPayload(
      input: normalized.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: history,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = ReviewImplementationRequestPayload(
      input: normalized.input,
      additionalInstructions: _addIns,
      acceptanceCriteria: acceptanceCriteria,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<ImageResult> createImage(String input,
      {int n = 1,
      String background = 'auto',
      List<ContextImage>? contextImages,
      ImageGenerationAspectRatio aspectRatio = ImageGenerationAspectRatio.square}) async {
    final parts = await contextImagesToPathList(contextImages);

    // If context images are present, use the EditImageRequestPayload flow.
    if (parts.isNotEmpty) {
      final resp = await _generateEditedImage(
        apiKey: apiKey,
        imagePaths: parts,
        prompt: input,
        aspectRatio: aspectRatio,
      );
      final result = _parseImageResponse(resp);
      result.rawJson = jsonEncode(resp);
      return result;
    } else {
      final payload =
          ImageRequestPayload(prompt: input, background: background, n: n, aspectRatio: aspectRatio);
      final resp = await _post(payload);
      final result = _parseImageResponse(resp);
      result.rawJson = jsonEncode(resp);
      return result;
    }
  }

  Future<Map<String, dynamic>> _generateEditedImage({
    required String apiKey,
    required List<String> imagePaths,
    required String prompt,
    required ImageGenerationAspectRatio aspectRatio,
  }) async {
    final uri = Uri.parse('https://api.openai.com/v1/images/edits');

    // 1. Create a MultipartRequest
    var request = http.MultipartRequest('POST', uri);

    // 2. Add Headers
    // CRITICAL: Do NOT set 'Content-Type': 'multipart/form-data' manually.
    // The request object handles the boundary automatically.
    request.headers['Authorization'] = 'Bearer $apiKey';

    final aspectRatioString = aspectRatioToString(aspectRatio);

    // 3. Add Fields (Text data)
    request.fields['prompt'] = prompt;
    request.fields['n'] = '1';
    request.fields['size'] = aspectRatioString;
    request.fields['model'] = 'gpt-image-1.5';

    // 4. Add Files
    // The 'image' file is required. Must be a valid PNG.
    for (int i = 0; i < imagePaths.length; i++) {
      final imagePath = imagePaths[i];
      var imageFile = await http.MultipartFile.fromPath(
        'image[]',
        imagePath,
        filename: 'image_name_$i',
        contentType: MediaType('image', imagePath.contains('png') ? 'png' : 'jpeg'),
      );
      request.files.add(imageFile);
    }

    try {
      // 5. Send the request
      var streamResponse = await request.send();

      // 6. Read the response
      var response = await http.Response.fromStream(streamResponse);

      if (response.statusCode == 200) {
        try {
          return jsonDecode(response.body) as Map<String, dynamic>;
        } catch (_) {
          throw UnexpectedResponseException(response.statusCode, 'Invalid JSON response');
        }
      } else {
        print('Error: ${response.statusCode}');
        print('Body: ${response.body}');
        throw UnexpectedResponseException(response.statusCode, 'Invalid JSON response');
      }
    } catch (e) {
      print('Exception during request: $e');
      throw UnexpectedResponseException(400, 'request failed: $e');
    }
  }

  ImageResult _parseImageResponse(Map<String, dynamic> resp) {
    final data = resp['data'];
    if (data is! List) {
      throw UnexpectedResponseException(200, 'Image response missing data array');
    }
    final List<String> b64s = [];
    for (final item in data) {
      if (item is Map && item['b64_json'] is String) b64s.add(item['b64_json'] as String);
    }
    if (b64s.isEmpty) throw UnexpectedResponseException(200, 'No b64_json images found in response');
    return ImageResult.fromBase64List(b64s, rawJson: jsonEncode(resp));
  }

  @override
  Future<ImageRatingResult> rateImage(
      {required String imageBase64, required String requirements, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = RateImageRequestPayload(
        imageBase64: imageBase64, requirements: requirements, additionalContextImages: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    final result = ImageRatingResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    return result;
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages}) {
    throw UnimplementedError();
  }

  @override
  Future<ImageResult> updateImage(
      {required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages}) {
    throw UnimplementedError();
  }

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input,
      required String artworkPresetInstructions,
      List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = CreateBfArtworkPromptRequestPayload(
        input: input, artworkPresetInstructions: artworkPresetInstructions, images: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    final result = ArtworkPromptResult.fromJson(jsonOut);
    result.rawJson = jsonEncode(resp);
    return result;
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork(
      {required String input, String? context, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final merged = _mergeImagineInput(input: input, context: context);
    final payload = ImagineArtworkRequestPayload(input: merged, images: parts);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);

    final result = ArtworkDescriptionResult.fromJson(jsonOut);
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final historyMessages = _parseConversationHistoryMessages(conversationHistoryJson);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = GenericPromptRequestPayload(
      input: normalized.input,
      additionalInstructions: _addIns,
      images: parts,
      conversationHistory: historyMessages,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );

    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    return SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
  }

  // ---------- QA Flow ----------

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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = ReviewTestsRequestPayload(
      input: normalized.input,
      qaInstructions: qaInstructions,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = ImplementTestsRequestPayload(
      input: normalized.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
  }

  @override
  Future<ScreenshotReviewResult> reviewScreenshot(String base64Image, String contextArgs) async {
    // We treat the screenshot as part of the context images, but the payload requires base64 directly.
    // RateImageRequestPayload handles 'input_image' type.
    final payload = ReviewScreenshotRequestPayload(
        input: 'Review attached screenshot.',
        contextArgs: contextArgs,
        additionalInstructions: _addIns,
        images: [
          {
            'type': 'input_image',
            'image_url': _asDataUrl(base64Image, 'image/png'),
          }
        ]);

    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);

    final result = ScreenshotReviewResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    return result.copyWith(originalImageBase64: base64Image, rawJson: jsonEncode(resp));
  }

  @override
  Future<SimpleTextResult> summarizeQa(String executionLog, {String? desiredFileName}) async {
    final payload = SummarizeQaRequestPayload(
        input: executionLog, additionalInstructions: _addIns, desiredFileName: desiredFileName);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    return SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
  }

  @override
  Future<SimpleTextResult> summarizeQaUpdate(String updateLog, {String? desiredFileName}) async {
    final payload = SummarizeQaUpdateRequestPayload(
        input: updateLog, additionalInstructions: _addIns, desiredFileName: desiredFileName);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    return SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = PlanQaUpdatesRequestPayload(
      input: normalized.input,
      qaInstructions: qaInstructions,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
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

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final structured = _buildStructuredPayloadContext(normalized.projectSnapshotContext);

    final payload = ReviewTestImplementationRequestPayload(
      input: normalized.input,
      acceptanceCriteria: acceptanceCriteria,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  String _mergeImagineInput({required String input, String? context}) {
    final i = input.trim();
    final c = (context ?? '').trim();
    if (c.isEmpty) return i;
    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  Future<T> _executePayload<T extends PersistableResult>(
      OpenAiRequestPayload payload, T Function(Map<String, dynamic>, {String? rawJson}) factory) async {
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    final raw = jsonEncode(resp);
    final result = factory(jsonOut, rawJson: raw);
    result.rawJson = raw;
    return result;
  }

  // ---------- HTTP helpers ----------
  Future<Map<String, dynamic>> _post(BaseRequestPayload payload,
      {String contentType = 'application/json'}) async {
    final payloadAsJsonMap = payload.toJson();
    final uri = payload.endpointUrl.isNotEmpty ? Uri.parse(payload.endpointUrl) : _defaultEndpoint;

    var jsonEncode2 = jsonEncode(payloadAsJsonMap);
    final res = await _http.post(
      uri,
      headers: {'Authorization': 'Bearer $apiKey', 'Content-Type': contentType},
      body: jsonEncode2,
    );

    print('after post: res.body ${res.body}');

    if (res.statusCode == 401) {
      throw UnauthorizedException(_safeErrorMessage(res.body), rawResponse: res.body);
    }
    if (res.statusCode == 429) {
      throw RateLimitException(_safeErrorMessage(res.body), rawResponse: res.body);
    }
    if (res.statusCode == 400) {
      throw BadRequestException(_safeErrorMessage(res.body), rawResponse: res.body);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw UnexpectedResponseException(res.statusCode, _safeErrorMessage(res.body), rawResponse: res.body);
    }

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw UnexpectedResponseException(res.statusCode, 'Invalid JSON response', rawResponse: res.body);
    }
  }

  Map<String, dynamic>? _extractFirstJson(Map<String, dynamic> resp) {
    final output = resp['output'];
    if (output is! List) return null;
    for (final item in output) {
      final content = (item is Map) ? item['content'] : null;
      if (content is! List) continue;
      for (final part in content) {
        if (part is Map) {
          final jsonPart = part['json'];
          if (jsonPart is Map<String, dynamic>) return jsonPart;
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

  String aspectRatioToString(ImageGenerationAspectRatio aspectRatio) {
    switch (aspectRatio) {
      case ImageGenerationAspectRatio.square:
        return '1024x1024';
      case ImageGenerationAspectRatio.landscape:
        return '1536x1024';
      case ImageGenerationAspectRatio.portrait:
        return '1024x1536';
    }
  }
}

class _StructuredPayloadContext {
  final List<ProjectFile>? projectFiles;
  final List<String>? contextSections;

  const _StructuredPayloadContext({
    this.projectFiles,
    this.contextSections,
  });

  const _StructuredPayloadContext.empty()
      : projectFiles = null,
        contextSections = null;
}
