import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_description_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/artwork_prompt_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_evaluation_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_plan_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_rating_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/image_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/rating.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/project_brainstorming/summary.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_image_payloads.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart';
import '../../utils/project_config.dart';

//PLAN implement Google's Ai gemini for text and image generation to match functionality of the open ai implementation. Create own set of payload abstractions to enable easy configuration for new services like I implemented for the various files in the open_ai_impl folder (so all files with).

class GeminiDataSource extends AiDataSource {
  GeminiDataSource({required this.apiKey, String model = 'gemini-2.0-pro-exp-02-05'})
      : _client = GeminiApiClient(apiKey: apiKey),
        _model = model;

  final String apiKey;
  final GeminiApiClient _client;
  final String _model;

  String get _addIns => ProjectConfigProvider.currentAdditional;

  // ---------- Coding ----------
  @override
  Future<CodeUpdateResult> continueCode(String input) async {
    final (instr, props) = GeminiPayloads.continueCoding(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) {
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    }
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> askForRefactoring(String prompt) => continueCode(prompt);

  @override
  Future<CodeUpdateResult> codeAllInOne(String input) => continueCode(input);

  @override
  Future<CodeUpdateResult> codeAllInOneGame(String input) async {
    final (instr, props) = GeminiPayloads.codeAllInOneGame(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input) async {
    final (instr, props) = GeminiPayloads.codeAllInOneWeb(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeResult> codeFunctionality(String prompt) async {
    final (instr, props) = GeminiPayloads.codeFunctionalityInOneFile(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: prompt, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeResult> codeUi(String prompt) async {
    final (instr, props) = GeminiPayloads.codeUiInOneFile(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: prompt, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(String input) async {
    final (instr, props) = GeminiPayloads.evaluateCurrentState(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeEvaluationResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> planImplementation(String input) async {
    final (instr, props) = GeminiPayloads.createImplementationPlan(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodePlanResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> reviewImplementation({required String input, required String acceptanceCriteria}) async {
    final (instr, props) = GeminiPayloads.reviewImplementation(_addIns, acceptanceCriteria);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodePlanResult.fromJson(jsonOut);
  }

  // ---------- Product ideation ----------
  @override
  Future<Rating> rateInput(String prompt) async {
    // Build schema inline (mirrors RateInputRequestPayload)
    final instr =
        'You are a precise advisor. Rate clarity/readiness of the project description and provide concise feedback and questions. Keep outputs actionable and within limits.';
    final props = <JsonPropery>[
      NumberPropery('score', minimum: 0.0, maximum: 10.0),
      StringPropery('reasoning', maxLength: 1250),
      ArrayPropery('feedback', itemsType: JsonPropertyType.string, maxItems: 5),
      ArrayPropery('questions', itemsType: JsonPropertyType.string, maxItems: 3),
    ];
    final payload = GeminiRequestPayload(instructions: instr, inputText: prompt, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary({required String newPrompt, String? existingSummary}) async {
    final openAiCompat = CreateSummaryRequestPayload(input: _mergeSummaryInput(newPrompt: newPrompt, existingSummary: existingSummary));
    final props = openAiCompat.properties; // array/object schema already prepared
    final instr = openAiCompat.instructions;
    final payload = GeminiRequestPayload(instructions: instr, inputText: openAiCompat.input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return Summary.fromJson(jsonOut);
  }

  String _mergeSummaryInput({required String newPrompt, String? existingSummary}) {
    if ((existingSummary ?? '').trim().isEmpty) return newPrompt.trim();
    return 'Existing summary (context, may be outdated):\n$existingSummary\n\nNew user prompt to integrate and improve upon:\n$newPrompt';
  }

  @override
  Future<List<String>> searchForInspiration(String description) async {
    // Simple structured list output
    final instr = 'Act as a creative product researcher. List inspiring, diverse app/product examples or patterns. Keep each item specific and concise.';
    final props = <JsonPropery>[
      ArrayPropery('ideas', itemsType: JsonPropertyType.string, maxItems: 10, itemsMaxLength: 300),
    ];
    final payload = GeminiRequestPayload(instructions: instr, inputText: description, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    final list = (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList(growable: false) ?? const <String>[];
    return list;
  }

  // ---------- Artwork pipeline helpers ----------
  @override
  Future<ArtworkDescriptionResult> imagineArtwork({required String input, String? context}) async {
    final (instr, props) = GeminiPayloads.imagineArtwork();
    final merged = _mergeImagineInput(input: input, context: context);
    final payload = GeminiRequestPayload(instructions: instr, inputText: merged, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return ArtworkDescriptionResult.fromJson(jsonOut);
  }

  @override
  Future<ArtworkPromptResult> createBfArtworkPrompt({required String input, required String artworkPresetInstructions}) async {
    // Reuse OpenAI wording for high-quality prompt structure
    final openAiCompat = CreateBfArtworkPromptRequestPayload(input: input, artworkPresetInstructions: artworkPresetInstructions);
    final instr = openAiCompat.instructions;
    final props = openAiCompat.properties;
    final payload = GeminiRequestPayload(instructions: instr, inputText: input + '\n\nPreset/Context:\n$artworkPresetInstructions', properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return ArtworkPromptResult.fromJson(jsonOut);
  }

  String _mergeImagineInput({required String input, String? context}) {
    final i = input.trim();
    final c = (context ?? '').trim();
    if (c.isEmpty) return i;
    return 'User input:\n$i\n\nContext/preset (optional):\n$c';
  }

  // ---------- Images ----------
  @override
  Future<ImageRatingResult> rateImage({required String imageBase64, required String requirements}) async {
    final payload = GeminiImagePayloads.rateImage(base64: imageBase64, requirements: requirements);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null) throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return ImageRatingResult.fromJson(jsonOut);
  }

  @override
  Future<ImageResult> createImage(String input, {int n = 1, String background = 'transparent'}) {
    // Not wired to Gemini image generation in this app; BlackForest is default elsewhere.
    throw UnimplementedError('Gemini text-to-image not configured in this app. Use BlackForestDatasourceImpl.');
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64, {double imagePromptStrength = 0.1}) {
    throw UnimplementedError('Gemini createImageFromImage not configured. Use BlackForestDatasourceImpl.');
  }

  @override
  Future<ImageResult> updateImage({required String prompt, required String imagePromptBase64}) {
    throw UnimplementedError('Gemini updateImage not configured. Use BlackForestDatasourceImpl.');
  }
}
//TODO Change the default model in GeminiDataSource to the stable documented default: - In GeminiDataSource constructor, set the default model parameter to 'gemini-1.5-pro-latest' (the API path builder already adds 'models/' in the URL). - Optionally keep the model parameter configurable for overrides.
