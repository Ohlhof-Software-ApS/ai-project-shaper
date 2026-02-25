//PLAN Add the conversation feature to open AI by doing as the additional information below outline. Additionally rework the way this project adds the code files to the AI API in the data source, by following adding file json objects to payload similar to how the conversation is added to Gemini API or Images as context. This is for both Data Sources. Also see more infos about this below. Also read through the conversation below, it might contain other tasks to do.
/*
//PLAN This is additional Input for the previous plan from a previous planning session with AI, does contain many up to date researched information, but also conversation 'clutter'
First Answer: Yes, this is absolutely possible and represents a **best practice** for interacting with modern LLMs. Sending distinct parts instead of one massive concatenated string provides clearer boundaries for the model, reduces the risk of the model getting confused by code comments (like accidental prompt injections), and aligns better with how multimodal models process inputs.

Here is a breakdown of the challenges and the best way to implement this.

### Are there challenges?
1. **API Limitations (File vs Text Parts):** Neither the standard Gemini nor OpenAI Chat Completions APIs have a native "code file" part type. You will still be sending them as **text parts**, but instead of joining them yourself, you pass them as individual objects in the `parts`/`content` array (e.g., `[ {type: "text", text: "file: main.dart\n..."}, {type: "text", text: "file: utils.dart\n..."} ]`).
2. **OpenAI Message Structure:** Your current `OpenAiRequestPayload` hardcodes the `input` array to a single `{ 'role': 'user' }` object. To support conversation history, you need to dynamically construct this array to include previous `'user'` and `'assistant'` messages.
3. **Refactoring the Builder:** Your `ProjectSnapshotBuilder` currently spits out a giant `String`. You will need to refactor it to return a list of structured objects.

---

### The Best Way to Implement This

#### Step 1: Create a Structured File Model
First, create a simple model to hold individual files instead of flattening them into a string.

```dart
// In models/project_snapshot_context.dart
class ProjectFile {
  final String filePath;
  final String content;

  ProjectFile({required this.filePath, required this.content});
}

class ProjectSnapshotContext {
  final List<ProjectFile>? coreFiles;
  final String? testsSnapshot;
  final String? assetsSnapshot;
  final String? note;

  const ProjectSnapshotContext({
    this.coreFiles,
    this.testsSnapshot,
    this.assetsSnapshot,
    this.note,
  });

  // ... update toPromptText() to fallback to string concatenation for legacy payloads if needed
}
```

#### Step 2: Update `ProjectSnapshotBuilder`
Modify `buildWholeCoreProjectFolderSnapshot` to return `List<ProjectFile>` instead of a `String`.

```dart
static Future<List<ProjectFile>> buildStructuredCoreSnapshot({String? rootPath}) async {
  final base = (rootPath ?? currentGlobalEditorRootPath).replaceAll('\\', '/');
  final coreProjectFolder = await ProjectConfigProvider.getCoreProjectFolderPath(base);
  final files = <ProjectFile>[];

  // ... (existing traversal logic) ...
  
        try {
          final file = File(path);
          final raw = await file.readAsString();
          final cleaned = FilePathCommentLineCleaner.removeLinesWithFilePathComments(raw, path);
          files.add(ProjectFile(filePath: path, content: cleaned));
        } catch (_) {}

  // ...
  return files;
}
```

#### Step 3: Support Conversation History & Multiple Parts in OpenAI
Update your `OpenAiRequestPayload` to accept `conversationHistory` and adapt its `toJson()` method. Also, allow passing multiple text parts.

```dart
// In open_ai_request_payload.dart

class OpenAiRequestPayload implements BaseRequestPayload {
  // ... existing fields ...
  final List<Map<String, dynamic>>? conversationHistory;
  final List<ProjectFile>? projectFiles;

  OpenAiRequestPayload({
    // ... existing constructor params ...
    this.conversationHistory,
    this.projectFiles,
  });

  @override
  Map<String, dynamic> toJson() {
    // 1. Build the current user message contents
    final List<Map<String, dynamic>> content = [];
    
    // Add text prompt
    content.add({ 'type': 'input_text', 'text': input });

    // Add Code Files as distinct parts
    if (projectFiles != null) {
      for (var file in projectFiles!) {
        content.add({
          'type': 'input_text',
          'text': '// file: ${file.filePath}\n${file.content}'
        });
      }
    }

    // Add images
    if (images != null && images!.isNotEmpty) {
      content.addAll(images!);
    }

    // 2. Build the Message Array (Input)
    final List<Map<String, dynamic>> inputMessages = [];
    
    // Inject history if present
    if (conversationHistory != null) {
      inputMessages.addAll(conversationHistory!);
    }

    // Inject current user message
    inputMessages.add({
      'role': 'user',
      'content': content,
    });

    return {
      'model': model,
      'instructions': instructions,
      'input': inputMessages, // Use the dynamically built message array
      'text': { /* ... your schema config ... */ }
    };
  }
}
```

#### Step 4: Map Conversation JSON in `OpenAiDataSource`
In `OpenAiDataSource.genericPrompt`, map your existing `conversationHistoryJson` into the format your OpenAI proxy expects (e.g., `role` and `content`).

```dart
// Inside OpenAiDataSource.genericPrompt

List<Map<String, dynamic>>? historyMessages;
if (conversationHistoryJson != null && conversationHistoryJson.trim().isNotEmpty) {
  final List<dynamic> parsedHistory = jsonDecode(conversationHistoryJson);
  historyMessages = parsedHistory.map((msg) {
    final label = msg['label'].toString().toLowerCase();
    final isAi = label.contains('ai');
    return {
      'role': isAi ? 'assistant' : 'user',
      'content': [
         { 'type': 'input_text', 'text': msg['content'] }
      ]
    };
  }).toList();
}

final payload = GenericPromptRequestPayload(
  input: prompt,
  additionalInstructions: _addIns,
  images: parts,
);

// Assuming you added these fields to GenericPromptRequestPayload
payload.conversationHistory = historyMessages;
payload.projectFiles = projectSnapshotContext?.coreFiles;
```

#### Step 5: Update `GeminiDataSource` (Optional but recommended)
You can apply the exact same logic to `GeminiDataSource`. Instead of wrapping everything in one `GeminiRequestPayload.textPart(...)`, you can loop over `projectSnapshotContext.coreFiles` and add a new `textPart` for each file to the `extraParts` list.

```dart
if (projectSnapshotContext?.coreFiles != null) {
  for (var file in projectSnapshotContext!.coreFiles!) {
    extraParts.add(
      GeminiRequestPayload.textPart('// file: ${file.filePath}\n${file.content}')
    );
  }
}
```

### Summary of the Flow
1. You gather files as distinct objects.
2. You map previous conversations into specific `{"role": "...", "content": [...]}` items.
3. You append the files and images into the `content`/`parts` array of the final `user` message.

This keeps your JSON payloads cleanly separated, improves prompt comprehension, and fulfills both of your goals seamlessly.

Second Updated Answer: I've run a web search on the latest OpenAI Responses API (`/v1/responses`).

Here is what the documentation reveals and how it perfectly solves your challenge: 

The new Responses API departs from the traditional Chat Completions `messages` array. It uses an `input` array, places `instructions` at the top level, and most importantly, it explicitly supports an **`input_file`** content type. This means you no longer have to hack your code files into text strings using `// file: name`. You can send them natively!

Here is how to properly tailor your project to this API.

### 1. Update `OpenAiRequestPayload` for the Responses API

The Responses API allows you to send an `input_file` with the `name` and `content` directly inside the `content` array of a user message. 

```dart
// In open_ai_request_payload.dart

class OpenAiRequestPayload implements BaseRequestPayload {
  // ... existing fields ...
  final List<Map<String, dynamic>>? conversationHistory;
  final List<ProjectFile>? projectFiles;

  OpenAiRequestPayload({
    // ... existing constructor params ...
    this.conversationHistory,
    this.projectFiles,
  });

  @override
  Map<String, dynamic> toJson() {
    // 1. Build the current user message contents
    final List<Map<String, dynamic>> contentItems = [];
    
    // Add text prompt
    contentItems.add({ 'type': 'input_text', 'text': input });

    // Add Code Files using Responses API's native `input_file`
    if (projectFiles != null) {
      for (var file in projectFiles!) {
        contentItems.add({
          'type': 'input_file',
          'name': file.filePath.split('/').last, // The filename
          'content': file.content               // The raw code string
        });
      }
    }

    // Add images (Assuming they are mapped to `input_image`)
    if (images != null && images!.isNotEmpty) {
      contentItems.addAll(images!);
    }

    // 2. Build the Input Array
    final List<Map<String, dynamic>> inputMessages = [];
    
    // Inject history if present
    if (conversationHistory != null) {
      inputMessages.addAll(conversationHistory!);
    }

    // Inject current user message
    inputMessages.add({
      'role': 'user',
      'content': contentItems,
    });

    // The Responses API schema natively matches your existing root fields!
    return {
      'model': model,
      'instructions': instructions,
      'input': inputMessages,
      // 'text': { ... } // Your existing format schema
    };
  }
}
```

### 2. Mapping the Conversation History

In your `OpenAiDataSource`, you still need to map the generic history into the structure the Responses API expects. 

```dart
// Inside OpenAiDataSource.genericPrompt

List<Map<String, dynamic>>? historyMessages;
if (conversationHistoryJson != null && conversationHistoryJson.trim().isNotEmpty) {
  final List<dynamic> parsedHistory = jsonDecode(conversationHistoryJson);
  historyMessages = parsedHistory.map((msg) {
    final label = msg['label'].toString().toLowerCase();
    final isAi = label.contains('ai');
    return {
      'role': isAi ? 'assistant' : 'user',
      'content': [
         { 'type': 'input_text', 'text': msg['content'] }
      ]
    };
  }).toList();
}

// Assuming you added these fields to GenericPromptRequestPayload
payload.conversationHistory = historyMessages;
payload.projectFiles = projectSnapshotContext?.coreFiles;
```

### 💡 Bonus: Native Conversation State
While the method above manually injects history into the `input` array, the web search revealed that the Responses API has **built-in state management**. 

Instead of managing and appending the history manually, you can optionally rely on OpenAI's backend by passing a `conversation` ID or `previous_response_id` in your top-level payload. If you decide to adopt that feature in the future, your payload would just need `conversation: '<conversation_id>'`, and OpenAI will automatically prepend all previous inputs and outputs!

*(Note: If you actually meant you do **not** use the Responses API but rather a custom wrapper/proxy that mimics its exact schema, the `input_file` structure provided above will still perfectly align with the standard specification found in the docs).*",
  "commit_message": "Refactor OpenAI payload to align with Responses API input_file schema and input array"
} ```
*/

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
        // Based on RateImageRequestPayload logic and instructions.
        // Structure: { "type": "input_image", "image_url": "data:mime;base64,..." }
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
  Future<CodeUpdateResult> continueCode(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        ContinueCodingRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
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
  Future<CodeEvaluationResult> evaluateCode(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        EvaluateCurrentStateRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodeEvaluationResult>(payload, CodeEvaluationResult.fromJson);
  }

  @override
  Future<CodePlanResult> planImplementation(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        CreateImplementationPlanRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<CodePlanResult> reviewImplementation(
      {required String input, required String acceptanceCriteria, List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = ReviewImplementationRequestPayload(
        input: input, additionalInstructions: _addIns, acceptanceCriteria: acceptanceCriteria, images: parts);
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
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);

    List<Map<String, dynamic>>? historyMessages;
    if (conversationHistoryJson != null && conversationHistoryJson.trim().isNotEmpty) {
      try {
        final parsedHistory = jsonDecode(conversationHistoryJson);
        if (parsedHistory is List) {
          historyMessages = parsedHistory.map<Map<String, dynamic>>((msg) {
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
        }
      } catch (_) {
        historyMessages = null;
      }
    }

    final mergedPrompt = _composePromptWithSnapshot(prompt, projectSnapshotContext);
    final payload = GenericPromptRequestPayload(
      input: mergedPrompt,
      additionalInstructions: _addIns,
      images: parts,
      conversationHistory: historyMessages,
      projectFiles: projectSnapshotContext?.coreFiles,
    );
    final resp = await _post(payload);
    final jsonOut = _extractFirstJson(resp);
    if (jsonOut == null) throw _jsonMissing(resp);
    return SimpleTextResult.fromJson(jsonOut, rawJson: jsonEncode(resp));
  }

  String _composePromptWithSnapshot(String prompt, ProjectSnapshotContext? snapshotContext) {
    if (snapshotContext == null) return prompt;

    final coreFiles = snapshotContext.coreFiles;
    if (coreFiles != null && coreFiles.isNotEmpty) {
      final sb = StringBuffer();
      if ((snapshotContext.note ?? '').trim().isNotEmpty) {
        sb.writeln('Project snapshot note: ${snapshotContext.note!.trim()}');
      }
      if ((snapshotContext.testsSnapshot ?? '').trim().isNotEmpty) {
        sb.writeln('## TESTS SNAPSHOT');
        sb.writeln(snapshotContext.testsSnapshot!.trim());
      }
      if ((snapshotContext.assetsSnapshot ?? '').trim().isNotEmpty) {
        sb.writeln('## ASSETS LIST');
        sb.writeln(snapshotContext.assetsSnapshot!.trim());
      }

      final extraContext = sb.toString().trim();
      if (extraContext.isEmpty) return prompt;
      return 'Use the following notes, tests snapshot, and assets list as additional context to answer the question: $prompt\n\n$extraContext';
    }

    final snapshotText = snapshotContext.toPromptText();
    if (snapshotText.trim().isEmpty) return prompt;
    return 'These are all the project\'s code files, tests, and assets list in a single string. '
        'Use it for additional context to answer the question: $prompt\n\n$snapshotText';
  }

  // ---------- QA Flow ----------

  @override
  Future<CodePlanResult> reviewTests(String input, String qaInstructions,
      {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = ReviewTestsRequestPayload(
        input: input, qaInstructions: qaInstructions, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<CodeUpdateResult> implementTests(String input, {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload =
        ImplementTestsRequestPayload(input: input, additionalInstructions: _addIns, images: parts);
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
  Future<CodePlanResult> planQaUpdates(String input, String qaInstructions,
      {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = PlanQaUpdatesRequestPayload(
        input: input, qaInstructions: qaInstructions, additionalInstructions: _addIns, images: parts);
    return _executePayload<CodePlanResult>(payload, CodePlanResult.fromJson);
  }

  @override
  Future<CodePlanResult> reviewTestImplementation(String input, String acceptanceCriteria,
      {List<ContextImage>? contextImages}) async {
    final parts = await _loadContextImagesAsOpenAiParts(contextImages);
    final payload = ReviewTestImplementationRequestPayload(
        input: input, acceptanceCriteria: acceptanceCriteria, additionalInstructions: _addIns, images: parts);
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

    if (res.statusCode == 401)
      throw UnauthorizedException(_safeErrorMessage(res.body), rawResponse: res.body);
    if (res.statusCode == 429) throw RateLimitException(_safeErrorMessage(res.body), rawResponse: res.body);
    if (res.statusCode == 400) throw BadRequestException(_safeErrorMessage(res.body), rawResponse: res.body);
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
