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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/base_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_image_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/rate_image_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:http/http.dart' as http;

import '../../utils/project_config.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/models/context_image.dart';

class OpenAiDataSource implements AiDataSource {
  final String apiKey;
  final http.Client _http;
  final Uri _defaultEndpoint;

  OpenAiDataSource(
      {required this.apiKey, http.Client? httpClient, String baseUrl = 'https://api.openai.com/v1/responses'})
      : _http = httpClient ?? http.Client(),
        _defaultEndpoint = Uri.parse(baseUrl);

  String get _addIns => ProjectConfigProvider.currentAdditional;

  @override
  Future<Rating> rateInput(String input, {List<ContextImage>? contextImages}) async {
    final resp = await _post(RateInputRequestPayload(input: input));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary({required String newPrompt, String? existingSummary, List<ContextImage>? contextImages}) async {
    final payload = CreateSummaryRequestPayload(
        input: _mergeSummaryInput(newPrompt: newPrompt, existingSummary: existingSummary));
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return Summary.fromJson(jsonOut);
  }

  @override
  Future<List<String>> searchForInspiration(String description, {List<ContextImage>? contextImages}) async {
    final resp = await _post(SearchInspirationRequestPayload(input: description));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList(growable: false) ?? const <String>[];
  }

  @override
  Future<CodeResult> codeUi(String input, {List<ContextImage>? contextImages}) => _codeRequest(CodeUiInOneFileRequestPayload(
        input: input,
      ));

  @override
  Future<CodeResult> codeFunctionality(String input, {List<ContextImage>? contextImages}) => _codeRequest(CodeFunctionalityInOneFileRequestPayload(
        input: input,
      ));

  Future<CodeResult> _codeRequest(OpenAiRequestPayload payload) async {
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt, {List<ContextImage>? contextImages}) async {
    final resp = await _post(RefactorCodeRequestPayload(
      input: prompt,
    ));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> continueCode(String input, {List<ContextImage>? contextImages}) async {
    final resp = await _post(ContinueCodingRequestPayload(input: input, additionalInstructions: _addIns));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> codeAllInOne(String input, {List<ContextImage>? contextImages}) async {
    final resp = await _post(CodeAllInOneRequestPayload(
      input: input,
    ));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input, {List<ContextImage>? contextImages}) async {
    final resp = await _post(CodeAllInOneGameRequestPayload(input: input, additionalInstructions: _addIns));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input, {List<ContextImage>? contextImages}) async {
    final resp = await _post(CodeAllInOneWebRequestPayload(input: input, additionalInstructions: _addIns));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  String _mergeSummaryInput({required String newPrompt, String? existingSummary}) {
    if ((existingSummary ?? '').trim().isEmpty) return newPrompt.trim();
    return 'Existing summary (context, may be outdated):\n$existingSummary\n\nNew user prompt to integrate and improve upon:\n$newPrompt';
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(String input, {List<ContextImage>? contextImages}) async {
    final resp =
        await _post(EvaluateCurrentStateRequestPayload(input: input, additionalInstructions: _addIns));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodeEvaluationResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> planImplementation(String input, {List<ContextImage>? contextImages}) async {
    final resp =
        await _post(CreateImplementationPlanRequestPayload(input: input, additionalInstructions: _addIns));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodePlanResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> reviewImplementation(
      {required String input, required String acceptanceCriteria, List<ContextImage>? contextImages}) async {
    final resp = await _post(ReviewImplementationRequestPayload(
        input: input, additionalInstructions: _addIns, acceptanceCriteria: acceptanceCriteria));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return CodePlanResult.fromJson(jsonOut);
  }

  @override
  Future<ImageResult> createImage(String input, {int n = 1, String background = 'auto', List<ContextImage>? contextImages}) async {
    final payload = ImageRequestPayload(prompt: input, background: background, n: n);
    final resp = await _post(payload);
    final data = resp['data'];
    if (data is! List) {
      throw UnexpectedResponseException(200, 'Image response missing data array');
    }
    final List<String> b64s = [];
    for (final item in data) {
      if (item is Map && item['b64_json'] is String) b64s.add(item['b64_json'] as String);
    }
    if (b64s.isEmpty) throw UnexpectedResponseException(200, 'No b64_json images found in response');
    return ImageResult.fromBase64List(b64s);
  }

  @override
  Future<ImageRatingResult> rateImage({required String imageBase64, required String requirements, List<ContextImage>? contextImages}) async {
    final payload = RateImageRequestPayload(imageBase64: imageBase64, requirements: requirements);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return ImageRatingResult.fromJson(jsonOut);
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1, List<ContextImage>? contextImages}) {
    throw UnimplementedError();
  }

  @override
  Future<ImageResult> updateImage({required String prompt, required String imagePromptBase64, List<ContextImage>? contextImages}) {
    throw UnimplementedError();
  }

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input, required String artworkPresetInstructions, List<ContextImage>? contextImages}) async {
    final payload = CreateBfArtworkPromptRequestPayload(
        input: input, artworkPresetInstructions: artworkPresetInstructions);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return ArtworkPromptResult.fromJson(jsonOut);
  }

  @override
  Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context, List<ContextImage>? contextImages}) async {
    final merged = _mergeImagineInput(input: input, context: context);
    final payload = ImagineArtworkRequestPayload(input: merged);
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');

    return ArtworkDescriptionResult.fromJson(jsonOut);
  }

  @override
  Future<SimpleTextResult> genericPrompt(String prompt, {List<ContextImage>? contextImages}) async {
    final resp = await _post(GenericPromptRequestPayload(input: prompt, additionalInstructions: _addIns));
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in response.');
    return SimpleTextResult.fromJson(jsonOut);
  }

  String _mergeImagineInput({required String input, String? context}) {
    final i = input.trim();
    final c = (context ?? '').trim();
    if (c.isEmpty) return i;
    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  // ---------- HTTP helpers ----------
  Future<Map<String, dynamic>> _post(BaseRequestPayload payload) async {
    final payloadAsJsonMap = payload.toJson();
    final uri = payload.endpointUrl.isNotEmpty ? Uri.parse(payload.endpointUrl) : _defaultEndpoint;

    final res = await _http.post(
      uri,
      headers: {'Authorization': 'Bearer $apiKey', 'Content-Type': 'application/json'},
      body: jsonEncode(payloadAsJsonMap),
    );

    if (res.statusCode == 401) throw UnauthorizedException(_safeErrorMessage(res.body));
    if (res.statusCode == 429) throw RateLimitException(_safeErrorMessage(res.body));
    if (res.statusCode == 400) throw BadRequestException(_safeErrorMessage(res.body));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw UnexpectedResponseException(res.statusCode, _safeErrorMessage(res.body));
    }

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw UnexpectedResponseException(res.statusCode, 'Invalid JSON response');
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
}
