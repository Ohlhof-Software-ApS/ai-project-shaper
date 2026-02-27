import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_payload_context_builder.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';

class OpenAiDataSource implements AiDataSource {
  final String apiKey;
  final http.Client _http;
  final Uri _defaultEndpoint;
  final Duration _requestTimeout;

  OpenAiDataSource({
    required this.apiKey,
    http.Client? httpClient,
    String baseUrl = 'https://api.openai.com/v1/responses',
    Duration requestTimeout = const Duration(minutes: 10),
  })  : _http = httpClient ?? http.Client(),
        _defaultEndpoint = Uri.parse(baseUrl),
        _requestTimeout = requestTimeout;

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

  ResponseParseException _jsonMissing(Map<String, dynamic> resp, {String? message}) {
    return ResponseParseException(
      message ?? 'Structured JSON not found in response.',
      statusCode: 200,
      rawResponse: jsonEncode(resp),
      retryable: true,
      phase: 'response_parse',
      detailsCode: 'OPENAI_MISSING_STRUCTURED_JSON',
    );
  }

  _ResolvedStructuredContext _resolveStructuredContext({
    required String input,
    ProjectSnapshotContext? projectSnapshotContext,
    String? conversationHistoryJson,
    bool allowConversationHistory = false,
  }) {
    final normalized = StructuredInputNormalizer.normalize(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
    );

    final structured = StructuredPayloadContextBuilder.build(
      projectSnapshotContext: normalized.projectSnapshotContext,
      conversationHistoryJson: conversationHistoryJson,
      allowConversationHistory: allowConversationHistory,
    );

    return _ResolvedStructuredContext(
      input: normalized.input,
      projectFiles: structured.projectFiles,
      contextSections: structured.contextSections,
      conversationHistory: structured.conversationHistory,
    );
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
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      allowConversationHistory: false,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = ContinueCodingRequestPayload(
      input: resolved.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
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
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      allowConversationHistory: false,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = EvaluateCurrentStateRequestPayload(
      input: resolved.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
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
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      conversationHistoryJson: conversationHistoryJson,
      allowConversationHistory: true,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = CreateImplementationPlanRequestPayload(
      input: resolved.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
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
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      allowConversationHistory: false,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = ReviewImplementationRequestPayload(
      input: resolved.input,
      additionalInstructions: _addIns,
      acceptanceCriteria: acceptanceCriteria,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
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
    final request = http.MultipartRequest('POST', uri);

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
      final imageFile = await http.MultipartFile.fromPath(
        'image[]',
        imagePath,
        filename: 'image_name_$i',
        contentType: MediaType('image', imagePath.contains('png') ? 'png' : 'jpeg'),
      );
      request.files.add(imageFile);
    }

    http.StreamedResponse streamResponse;
    try {
      // 5. Send the request
      streamResponse = await request.send().timeout(_requestTimeout);
    } on TimeoutException {
      throw NetworkException(
        'OpenAI image edit request timeout',
        statusCode: 408,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_IMAGE_EDIT_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error during OpenAI image edit request: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_IMAGE_EDIT_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error during OpenAI image edit request: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_IMAGE_EDIT_CLIENT_EXCEPTION',
      );
    }

    // 6. Read the response
    final response = await http.Response.fromStream(streamResponse);

    _throwOnHttpError(response.statusCode, response.body, phase: 'request');

    try {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ResponseParseException(
        'Invalid JSON response from OpenAI image edit endpoint',
        statusCode: response.statusCode,
        rawResponse: response.body,
        retryable: true,
        phase: 'response_parse',
        detailsCode: 'OPENAI_IMAGE_EDIT_INVALID_JSON',
      );
    }
  }

  ImageResult _parseImageResponse(Map<String, dynamic> resp) {
    final data = resp['data'];
    if (data is! List) {
      throw ResponseParseException(
        'Image response missing data array',
        statusCode: 200,
        rawResponse: jsonEncode(resp),
        retryable: true,
        phase: 'response_parse',
        detailsCode: 'OPENAI_IMAGE_DATA_ARRAY_MISSING',
      );
    }
    final List<String> b64s = [];
    for (final item in data) {
      if (item is Map && item['b64_json'] is String) b64s.add(item['b64_json'] as String);
    }
    if (b64s.isEmpty) {
      throw ResponseParseException(
        'No b64_json images found in response',
        statusCode: 200,
        rawResponse: jsonEncode(resp),
        retryable: true,
        phase: 'response_parse',
        detailsCode: 'OPENAI_IMAGE_B64_MISSING',
      );
    }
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
    final resolved = _resolveStructuredContext(
      input: prompt,
      projectSnapshotContext: projectSnapshotContext,
      conversationHistoryJson: conversationHistoryJson,
      allowConversationHistory: true,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = GenericPromptRequestPayload(
      input: resolved.input,
      additionalInstructions: _addIns,
      images: parts,
      conversationHistory: resolved.conversationHistory,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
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
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      allowConversationHistory: false,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = ReviewTestsRequestPayload(
      input: resolved.input,
      qaInstructions: qaInstructions,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> implementTests(
    String input, {
    List<ContextImage>? contextImages,
    ProjectSnapshotContext? projectSnapshotContext,
  }) async {
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      allowConversationHistory: false,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = ImplementTestsRequestPayload(
      input: resolved.input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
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
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      allowConversationHistory: false,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = PlanQaUpdatesRequestPayload(
      input: resolved.input,
      qaInstructions: qaInstructions,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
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
    final resolved = _resolveStructuredContext(
      input: input,
      projectSnapshotContext: projectSnapshotContext,
      allowConversationHistory: false,
    );

    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = ReviewTestImplementationRequestPayload(
      input: resolved.input,
      acceptanceCriteria: acceptanceCriteria,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: resolved.projectFiles,
      contextSections: resolved.contextSections,
      conversationHistory: resolved.conversationHistory,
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

    final body = jsonEncode(payloadAsJsonMap);
    http.Response res;
    try {
      res = await _http.post(
        uri,
        headers: {'Authorization': 'Bearer $apiKey', 'Content-Type': contentType},
        body: body,
      ).timeout(_requestTimeout);
    } on TimeoutException {
      throw NetworkException(
        'Request timeout contacting OpenAI. Please try again.',
        statusCode: 408,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_TIMEOUT',
      );
    } on SocketException catch (e) {
      throw NetworkException(
        'Network error contacting OpenAI: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_SOCKET_EXCEPTION',
      );
    } on http.ClientException catch (e) {
      throw NetworkException(
        'HTTP client error contacting OpenAI: ${e.message}',
        statusCode: 0,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_CLIENT_EXCEPTION',
      );
    }

    _throwOnHttpError(res.statusCode, res.body, phase: 'request');

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ResponseParseException(
        'Invalid JSON response from OpenAI',
        statusCode: res.statusCode,
        rawResponse: res.body,
        retryable: true,
        phase: 'response_parse',
        detailsCode: 'OPENAI_INVALID_JSON_RESPONSE',
      );
    }
  }

  void _throwOnHttpError(int statusCode, String body, {required String phase}) {
    final msg = _safeErrorMessage(body);

    if (statusCode == 401) {
      throw UnauthorizedException(
        msg,
        rawResponse: body,
        phase: phase,
        detailsCode: 'OPENAI_HTTP_401_UNAUTHORIZED',
      );
    }
    if (statusCode == 429) {
      throw RateLimitException(
        msg,
        rawResponse: body,
        phase: phase,
        detailsCode: 'OPENAI_HTTP_429_RATE_LIMIT',
      );
    }
    if (statusCode == 400) {
      throw BadRequestException(
        msg,
        rawResponse: body,
        phase: phase,
        detailsCode: 'OPENAI_HTTP_400_BAD_REQUEST',
      );
    }

    if (statusCode == 408) {
      throw UnexpectedResponseException(
        statusCode,
        msg,
        rawResponse: body,
        failureCategory: AiFailureCategory.httpFailure,
        retryable: true,
        phase: phase,
        detailsCode: 'OPENAI_HTTP_408_TIMEOUT',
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
        detailsCode: 'OPENAI_HTTP_${statusCode}_SERVER',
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
        detailsCode: 'OPENAI_HTTP_${statusCode}_CLIENT',
      );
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

class _ResolvedStructuredContext {
  final String input;
  final List<ProjectFile>? projectFiles;
  final List<String>? contextSections;
  final List<Map<String, dynamic>>? conversationHistory;

  const _ResolvedStructuredContext({
    required this.input,
    this.projectFiles,
    this.contextSections,
    this.conversationHistory,
  });
}
