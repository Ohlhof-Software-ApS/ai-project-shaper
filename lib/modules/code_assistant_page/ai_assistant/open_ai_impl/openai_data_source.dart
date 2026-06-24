import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_image_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/project_file.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/structured_input_normalizer.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/utils/conversation_parser.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/marketing_assistant_result.dart';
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
    Duration requestTimeout = const Duration(minutes: 60),
  })  : _http = httpClient ?? http.Client(),
        _defaultEndpoint = Uri.parse(baseUrl),
        _requestTimeout = requestTimeout;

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

  @override
  Future<CodeUpdateResult> continueCode({
    List<ContextImage>? contextImages,
    required List<ProjectFile> projectFiles,
    List<String>? contextSections,
  }) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = ContinueCodingRequestPayload(
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: projectFiles,
      contextSections: contextSections,
    );
    return _executePayload<CodeUpdateResult>(payload, CodeUpdateResult.fromJson);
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
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final root = currentGlobalEditorRootPath;
    final primaryScope =
        (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) ? scopeFolderPaths.first : null;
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

    final payload = CreateImplementationPlanRequestPayload(
      input: input,
      additionalInstructions: _addIns,
      images: parts,
      projectFiles: projectFiles,
      contextSections: contextSections,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
      allowedExtensions: allowedFileExtensions,
      coreFolder: coreFolderStr,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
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
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final root = currentGlobalEditorRootPath;
    final primaryScope =
        (scopeFolderPaths != null && scopeFolderPaths.isNotEmpty) ? scopeFolderPaths.first : null;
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

    final payload = ReviewImplementationRequestPayload(
      input: input,
      additionalInstructions: _addIns,
      acceptanceCriteria: acceptanceCriteria,
      images: parts,
      projectFiles: projectFiles,
      contextSections: contextSections,
      coreFolder: coreFolderStr,
      allowedExtensions: allowedFileExtensions,
    );
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<ImageResult> createImage(String input,
      {int n = 1,
      String background = 'auto',
      List<ContextImage>? contextImages,
      String? aspectRatio,
      String? resolution}) async {
    final parts = await contextImagesToPathList(contextImages);

    // If context images are present, use the EditImageRequestPayload flow.
    if (parts.isNotEmpty) {
      final resp = await _generateEditedImage(
        apiKey: apiKey,
        imagePaths: parts,
        prompt: input,
        aspectRatio: aspectRatio,
        resolution: resolution,
      );
      final result = _parseImageResponse(resp);
      result.rawJson = jsonEncode(resp);
      return result;
    } else {
      final payload = ImageRequestPayload(
          prompt: input, background: background, n: n, aspectRatio: aspectRatio, resolution: resolution);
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
    String? aspectRatio,
    String? resolution,
  }) async {
    final uri = Uri.parse('https://api.openai.com/v1/images/edits');

    // 1. Create a MultipartRequest
    final request = http.MultipartRequest('POST', uri);

    // 2. Add Headers
    // CRITICAL: Do NOT set 'Content-Type': 'multipart/form-data' manually.
    // The request object handles the boundary automatically.
    request.headers['Authorization'] = 'Bearer $apiKey';

    final aspectRatioString = mapOpenAiAspectRatio(aspectRatio);

    // 3. Add Fields (Text data)
    request.fields['prompt'] = prompt;
    request.fields['n'] = '1';
    request.fields['size'] = aspectRatioString;
    request.fields['model'] = 'gpt-image-1.5';
    request.fields['background'] = 'transparent';
    request.fields['output_format'] = 'png';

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

  String mapOpenAiAspectRatio(String? ratio) {
    if (ratio == '16:9' || ratio == '3:2' || ratio == '21:9') return '1536x1024';
    if (ratio == '9:16' || ratio == '2:3' || ratio == '3:4' || ratio == '4:5') return '1024x1536';
    return '1024x1024';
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
  Future<ArtworkDescriptionResult> imagineArtwork(
      {required String input, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = ImagineArtworkRequestPayload(input: input, images: parts);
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
    List<ProjectFile>? projectFiles,
    List<String>? contextSections,
  }) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = GenericPromptRequestPayload(
      input: prompt,
      additionalInstructions: _addIns,
      images: parts,
      conversationHistory: ConversationParser.parseConversationHistory(conversationHistoryJson),
      projectFiles: projectFiles,
      contextSections: contextSections,
    );

    final resp = await _post(payload);

    // NEW: Handle unstructured text fallback
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut != null && jsonOut.containsKey('content')) {
      return SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
    } else {
      final rawText = _extractRawText(resp) ?? '';
      return SimpleTextResult(
        fileName: 'answer.md',
        content: rawText,
        commitMessage: 'Generic assistant answer',
        rawJson: jsonEncode(resp),
      );
    }
  }

  @override
  Future<MarketingAssistantResult> marketingAssistant(
    String prompt, {
    required List<ContextImage> contextImages,
  }) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    final payload = MarketingAssistantRequestPayload(
      input: prompt,
      images: parts,
      additionalInstructions: _addIns,
    );

    return _executePayload<MarketingAssistantResult>(
      payload,
      (json, {rawJson}) =>
          MarketingAssistantResult.fromJson(json, contextImages: contextImages, rawJson: rawJson),
    );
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
    final Duration overrideTimeOut = Duration(minutes: 61);
    print('overrideDuration: $overrideTimeOut');
    try {
      res = await _http
          .post(
            uri,
            headers: {'Authorization': 'Bearer $apiKey', 'Content-Type': contentType},
            body: body,
          )
          .timeout(overrideTimeOut);
    } on TimeoutException {
      throw NetworkException(
        'Request timeout contacting OpenAI. Please try again.',
        statusCode: 408,
        retryable: true,
        phase: 'request_start',
        detailsCode: 'OPENAI_CLIENT_TIMEOUT',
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

  String? _extractRawText(Map<String, dynamic> resp) {
    final output = resp['output'];
    if (output is! List || output.isEmpty) return null;
    final sb = StringBuffer();
    for (final item in output) {
      final content = (item is Map) ? item['content'] : null;
      if (content is! List) continue;
      for (final part in content) {
        if (part is Map && part['text'] is String) {
          sb.write(part['text']);
        }
      }
    }
    final text = sb.toString().trim();
    return text.isEmpty ? null : text;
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
}
//TODO 1) Add `projectRoot` and `additionalInstructions` as `final String` properties to the class and require them in the constructor. 2) Delete the `_addIns` getter. 3) Replace all uses of `currentGlobalEditorRootPath` in this file with `projectRoot`. 4) Replace all uses of `_addIns` with `additionalInstructions`. 5) In `planImplementation` and `reviewImplementation`, aggressively remove `ProjectConfigProvider.getCurrentScopeFolderPath(root)` as a fallback for missing scopes. Purely use the extracted `primaryScope` (derived from `scopeFolderPaths`) when calling `ProjectConfigProvider.getCoreProjectFolderPath(...)` and `ProjectConfigProvider.getAllowedFileExtensions(...)`.
