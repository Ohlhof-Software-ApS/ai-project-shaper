# Applied tasks report

- Applied tasks: 8
- Created files: 2
  - lib/modules/code_assistant_page/models/context_image.dart
  - lib/modules/code_assistant_page/widgets/context_images_selector.dart

## Details by file
- lib/modules/code_assistant_page/models/context_image.dart
  - Create `lib/modules/code_assistant_page/models/context_image.dart`. It should be a simple class with `String path` and `String description`.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Update `AiDataSource` in `lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart`. Add named parameter `{List<ContextImage>? contextImages}` to all methods that involve text generation or planning (e.g., `codeUi`, `codeFunctionality`, `planImplementation`, `genericPrompt`, etc.).
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Update `AiCodeAssistantPage` in `lib/modules/code_assistant_page/code_assistant_page.dart`. 1. Add a state variable `List<ContextImage> _contextImages`. 2. Update all `onGenerate...` callback typedefs and default static methods to accept `{List<ContextImage>? contextImages}`. 3. Update `_startJob` to pass `_contextImages` to the generator. 4. Add the `ContextImagesSelector` widget (task below) into the UI, likely above the `GrowingMultilineField` or in the side panel/action area.
- lib/modules/code_assistant_page/widgets/context_images_selector.dart
  - Create `lib/modules/code_assistant_page/widgets/context_images_selector.dart`. This widget should: 1. Accept the current list of `ContextImage`s. 2. Allow adding images via `EditorFilePickerButton` (filtering for images). 3. Display selected images in a list or grid with a thumbnail (using `File`), a text field for the description, and a remove button. 4. Provide a 'Clear All' button. 5. Use callbacks to notify the parent of changes (add, remove, update description).
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
  - Modify `GeminiRequestPayload` in `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart`. Update `toJson` to actually use `extraParts`. The `parts` array in `contents` should be constructed by spreading `extraParts` before the input text part: `[...extraParts, {'text': inputText}]`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Update `GeminiDataSource` in `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart`. 1. Update all method signatures to accept `contextImages`. 2. Create a private helper method `Future<List<Map<String, dynamic>>> _processContextImages(List<ContextImage>? images)` that: - Takes the first 5 images. - Reads each file as bytes and converts to base64. - Constructs the parts: one `{text: ...}` part for the description (if present) and one `{inlineData: ...}` part for the image. - Returns the list of parts. 3. Call this helper in every method and pass the result as `extraParts` to `GeminiRequestPayload`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Update `OpenAiDataSource` in `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart` to match the new `AiDataSource` signatures (accept `contextImages` but ignore them).
- lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
  - Update `BlackForestDatasourceImpl` in `lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart` to match the new `AiDataSource` signatures (accept `contextImages` but ignore them).
