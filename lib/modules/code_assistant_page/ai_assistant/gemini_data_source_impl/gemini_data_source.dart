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
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart';

class GeminiDataSource extends AiDataSource {
  GeminiDataSource({required this.apiKey, String model = 'gemini-3-pro-preview'})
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
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeUpdateResult> codeAllInOneWeb(String input) async {
    final (instr, props) = GeminiPayloads.codeAllInOneWeb(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeUpdateResult.fromJson(jsonOut);
  }

  @override
  Future<CodeResult> codeFunctionality(String prompt) async {
    final (instr, props) = GeminiPayloads.codeFunctionalityInOneFile(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: prompt, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeResult> codeUi(String prompt) async {
    final (instr, props) = GeminiPayloads.codeUiInOneFile(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: prompt, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeResult.fromJson(jsonOut);
  }

  @override
  Future<CodeEvaluationResult> evaluateCode(String input) async {
    final (instr, props) = GeminiPayloads.evaluateCurrentState(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodeEvaluationResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> planImplementation(String input) async {
    final (instr, props) = GeminiPayloads.createImplementationPlan(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return CodePlanResult.fromJson(jsonOut);
  }

  @override
  Future<CodePlanResult> reviewImplementation(
      {required String input, required String acceptanceCriteria}) async {
    final (instr, props) = GeminiPayloads.reviewImplementation(_addIns, acceptanceCriteria);
    final payload = GeminiRequestPayload(instructions: instr, inputText: input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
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
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return Rating.fromJson(jsonOut);
  }

  @override
  Future<Summary> createSummary({required String newPrompt, String? existingSummary}) async {
    final openAiCompat = CreateSummaryRequestPayload(
        input: _mergeSummaryInput(newPrompt: newPrompt, existingSummary: existingSummary));
    final props = openAiCompat.properties; // array/object schema already prepared
    final instr = openAiCompat.instructions;
    final payload =
        GeminiRequestPayload(instructions: instr, inputText: openAiCompat.input, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return Summary.fromJson(jsonOut);
  }

  String _mergeSummaryInput({required String newPrompt, String? existingSummary}) {
    if ((existingSummary ?? '').trim().isEmpty) return newPrompt.trim();
    return 'Existing summary (context, may be outdated):\n$existingSummary\n\nNew user prompt to integrate and improve upon:\n$newPrompt';
  }

  @override
  Future<List<String>> searchForInspiration(String description) async {
    // Simple structured list output
    final instr =
        'Act as a creative product researcher. List inspiring, diverse app/product examples or patterns. Keep each item specific and concise.';
    final props = <JsonPropery>[
      ArrayPropery('ideas', itemsType: JsonPropertyType.string, maxItems: 10, itemsMaxLength: 300),
    ];
    final payload = GeminiRequestPayload(instructions: instr, inputText: description, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    final list =
        (jsonOut['ideas'] as List?)?.map((e) => e.toString()).toList(growable: false) ?? const <String>[];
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
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return ArtworkDescriptionResult.fromJson(jsonOut);
  }

  @override
  Future<ArtworkPromptResult> createArtworkPrompt(
      {required String input, required String artworkPresetInstructions}) async {
    // Reuse OpenAI wording for high-quality prompt structure
    final openAiCompat = CreateBfArtworkPromptRequestPayload(
        input: input, artworkPresetInstructions: artworkPresetInstructions);
    final instr = openAiCompat.instructions;
    final props = openAiCompat.properties;
    final payload = GeminiRequestPayload(
        instructions: instr,
        inputText: input + '\n\nPreset/Context:\n$artworkPresetInstructions',
        properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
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
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return ImageRatingResult.fromJson(jsonOut);
  }

  @override
  Future<ImageResult> createImage(String input, {int n = 3, String background = 'auto'}) async {
    // 2. Construct the payload for the generateContent endpoint
    final payload = {
      'contents': [
        {
          'parts': [
            {'text': input}
          ]
        }
      ],
      'generationConfig': {
        'candidateCount': 1,
        'imageConfig': {'aspectRatio': '16:9', 'imageSize': '2K'}
      }
    };

    // 3. Call the API (reusing your existing generateContent helper)
    // Note: Ensure your helper points to 'gemini-3-pro-image-preview' or 'gemini-2.5-flash-image'
    final resp = await _client.generateContent(
      model: 'gemini-3-pro-image-preview',
      payload: payload,
    );

    // 4. Parse the new response structure
    // Expected: { "candidates": [ { "content": { "parts": [ { "inlineData": { "data": "..." } } ] } } ] }
    final candidates = resp['candidates'];

    // Basic error handling if the key is missing (e.g., due to safety blocking)
    if (candidates is! List) {
      if (resp['promptFeedback'] != null) {
        // Often happens if the prompt triggers a safety block immediately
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
            // Check for the inlineData wrapper used by Gemini images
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

    return ImageResult.fromBase64List(b64s);
  }

  @override
  Future<ImageResult> createImageFromImage(String prompt, String imagePromptBase64,
      {double imagePromptStrength = 0.1}) async {
    return _generateMultimodal(prompt, imagePromptBase64);
  }

  @override
  Future<ImageResult> updateImage({required String prompt, required String imagePromptBase64}) async {
    // Gemini does not support masking/inpainting via the standard generateContent endpoint yet.
    // This acts as an "Image Variation" or "Image Prompting" request (Image + Text -> New Image).
    return _generateMultimodal(prompt, imagePromptBase64);
  }

  /// Shared helper for multimodal (Text + Image) generation
  Future<ImageResult> _generateMultimodal(String prompt, String base64Image) async {
    // 1. Clean Base64 and detect MIME type
    String cleanBase64 = base64Image;
    String mimeType = 'image/jpeg'; // Default

    if (base64Image.contains(',') && base64Image.contains(';base64')) {
      // Handle "data:image/png;base64,AAAA..." format
      final parts = base64Image.split(',');
      cleanBase64 = parts.last;

      // Extract mime, e.g., "data:image/png;base64" -> "image/png"
      final header = parts.first;
      if (header.contains(':') && header.contains(';')) {
        mimeType = header.split(':')[1].split(';')[0];
      }
    }

    // 2. Construct Payload
    // Note: 'imagePromptStrength' is not supported by Gemini API yet
    // and is omitted from the payload.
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

    // 3. Call API
    final resp = await _client.generateContent(
      model: 'gemini-3-pro-image-preview', // or 'gemini-2.5-flash-image'
      payload: payload,
    );

    // 4. Parse Response (Identical logic to createImage)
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
            // Check for inlineData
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

    return ImageResult.fromBase64List(b64s);
  }

  @override
  Future<SimpleTextResult> genericPrompt(String prompt) async {
    final (instr, props) = GeminiPayloads.genericPrompt(_addIns);
    final payload = GeminiRequestPayload(instructions: instr, inputText: prompt, properties: props);
    final resp = await _client.generateContent(model: _model, payload: payload.toJson());
    final jsonOut = GeminiApiClient.extractFirstJson(resp);
    if (jsonOut == null)
      throw UnexpectedResponseException(200, 'Structured JSON not found in Gemini response.');
    return SimpleTextResult.fromJson(jsonOut);
  }
}
//TODO Update `GeminiDataSource` in `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart`. 1. Update all method signatures to accept `contextImages`. 2. Create a private helper method `Future<List<Map<String, dynamic>>> _processContextImages(List<ContextImage>? images)` that: - Takes the first 5 images. - Reads each file as bytes and converts to base64. - Constructs the parts: one `{text: ...}` part for the description (if present) and one `{inlineData: ...}` part for the image. - Returns the list of parts. 3. Call this helper in every method and pass the result as `extraParts` to `GeminiRequestPayload`.
