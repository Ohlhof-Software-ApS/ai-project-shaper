# Applied tasks report

- Applied tasks: 14
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/models/project_snapshot_context.dart
  - Define `class ProjectFile { final String filePath; final String content; ProjectFile({required this.filePath, required this.content}); }`. Update `ProjectSnapshotContext` to include `final List<ProjectFile>? coreFiles;` in its fields and constructor. Update `toPromptText()` to concatenate the contents of `coreFiles` (if present and `coreSnapshot` is null) with file path headers to maintain backward compatibility.
- lib/modules/code_assistant_page/utils/project_snapshot_builder.dart
  - Implement `static Future<List<ProjectFile>> buildStructuredCoreSnapshot({String? rootPath})` which performs the same directory traversal as `buildWholeCoreProjectFolderSnapshot` but returns a list of `ProjectFile` objects. Update `buildWholeCoreProjectFolderSnapshot` to call `buildStructuredCoreSnapshot` and join the files into a string. Update `buildProjectSnapshotContext` to call `buildStructuredCoreSnapshot` and assign the result to the `coreFiles` parameter of `ProjectSnapshotContext`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart
  - Add `final List<Map<String, dynamic>>? conversationHistory;` and `final List<ProjectFile>? projectFiles;` to the `OpenAiRequestPayload` class. Update the constructor. Rewrite `toJson()` to build the `input` array dynamically: create an `inputMessages` list, add all items from `conversationHistory` if present, and then append the current user message. For the current user message's `content` array, add the `input_text` part, then iterate over `projectFiles` and add `{ 'type': 'input_file', 'name': file.filePath.split('/').last, 'content': file.content }` for each file. Finally, add any `images`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart
  - Update `GenericPromptRequestPayload` constructor to accept `List<Map<String, dynamic>>? conversationHistory` and `List<ProjectFile>? projectFiles` as optional parameters, and pass them to the `super` constructor.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - In `genericPrompt`, decode `conversationHistoryJson` into a `List<dynamic>`. Map each message into OpenAI's format: `{'role': isAi ? 'assistant' : 'user', 'content': [{'type': 'input_text', 'text': msg['content']}]}` where `isAi` is determined by checking if `label` contains 'ai'. Pass this mapped list and `projectSnapshotContext?.coreFiles` to `GenericPromptRequestPayload`. Ensure that if `coreFiles` are provided, the massive text snapshot string is NOT appended to the user prompt.
  - Update all overriding coding and evaluation methods in `OpenAiDataSource` to accept the new `List<ProjectFile>? projectFiles` optional named parameter to match the updated `AiDataSource` interface.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
  - Add `final List<Map<String, dynamic>>? conversationHistory;` and `final List<ProjectFile>? projectFiles;` to `GeminiRequestPayload` and its constructor. In `toJson()`, if `projectFiles` is not null, map each file to `{'text': '// file: ${file.filePath}\n${file.content}'}` and add them to `contentParts`. Build the top-level `contents` array by adding all items from `conversationHistory` (if present) followed by the current user message object containing `contentParts`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - In `genericPrompt`, decode `conversationHistoryJson` into a `List<dynamic>`. Map each message into Gemini's format: `{'role': isAi ? 'model' : 'user', 'parts': [{'text': msg['content']}]}` where `isAi` is determined by checking if `label` contains 'ai'. Pass this mapped list and `projectSnapshotContext?.coreFiles` to `GeminiRequestPayload`. Remove the old logic that injected the raw `conversationHistoryJson` string into `extraParts`.
  - Update all overriding coding and evaluation methods in `GeminiDataSource` to accept the new `List<ProjectFile>? projectFiles` optional named parameter to match the updated `AiDataSource` interface.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Update all coding and evaluation method signatures (e.g., `continueCode`, `askForRefactoring`, `codeAllInOne`, `codeAllInOneGame`, `codeAllInOneWeb`, `codeFunctionality`, `codeUi`, `evaluateCode`, `planImplementation`, `reviewImplementation`, `reviewTests`, `implementTests`, `planQaUpdates`, `reviewTestImplementation`) to accept an optional named parameter `List<ProjectFile>? projectFiles`.
- lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
  - Update all overriding coding and evaluation methods in `BlackForestDatasourceImpl` to accept the new `List<ProjectFile>? projectFiles` optional named parameter to match the updated `AiDataSource` interface.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Update constructors of all relevant request payloads (e.g., `ContinueCodingRequestPayload`, `CodeAllInOneGameRequestPayload`, `CodeAllInOneWebRequestPayload`, `EvaluateCurrentStateRequestPayload`, `CreateImplementationPlanRequestPayload`, `ReviewImplementationRequestPayload`) to accept `List<ProjectFile>? projectFiles` and pass it to the `super` constructor.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/qa_ai_requests_payloads.dart
  - Update constructors of all relevant QA request payloads (e.g., `ReviewTestsRequestPayload`, `ImplementTestsRequestPayload`, `PlanQaUpdatesRequestPayload`, `ReviewTestImplementationRequestPayload`) to accept `List<ProjectFile>? projectFiles` and pass it to the `super` constructor.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Ensure `GeminiPayloads` and `GeminiRequestPayload` usage in `GeminiDataSource` coding methods can gracefully pass along `projectFiles` in the future if supplied. Currently, `GeminiRequestPayload` expects `projectFiles`, so ensure the instantiation inside `GeminiDataSource` methods like `continueCode` passes `projectFiles: projectFiles` to `GeminiRequestPayload`.
