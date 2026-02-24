# Applied tasks report

- Applied tasks: 6
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/models/project_snapshot_context.dart
  - Create a new class `ProjectFile` with `final String filePath;` and `final String content;`. Update `ProjectSnapshotContext` to include `final List<ProjectFile>? coreFiles;`. Modify the constructor to accept it. Update the `toPromptText()` method to gracefully fallback to formatting `coreFiles` into a single string (if present) to remain backward compatible.
- lib/modules/code_assistant_page/utils/project_snapshot_builder.dart
  - Add a new method `static Future<List<ProjectFile>> buildStructuredCoreSnapshot({String? rootPath})` that traverses the project files just like `buildWholeCoreProjectFolderSnapshot` but returns a list of `ProjectFile` instances instead of a concatenated string. Update `buildProjectSnapshotContext` to call this new method and assign the result to `coreFiles` in `ProjectSnapshotContext`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart
  - Update `OpenAiRequestPayload` to accept `final List<Map<String, dynamic>>? conversationHistory;` and `final List<ProjectFile>? projectFiles;` in its constructor. Refactor the `toJson()` method: create a `contentItems` list, add the text input, loop through `projectFiles` to add `{ 'type': 'input_file', 'name': file.filePath.split('/').last, 'content': file.content }`, and add any images. Then, create an `inputMessages` list, append `conversationHistory` if available, and add the final user message `{ 'role': 'user', 'content': contentItems }`. Assign `inputMessages` to the `input` field of the output map.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart
  - Update `GenericPromptRequestPayload` to accept `List<Map<String, dynamic>>? conversationHistory` and `List<ProjectFile>? projectFiles` in its constructor and pass them to the `super` constructor of `OpenAiRequestPayload`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - In `OpenAiDataSource.genericPrompt`, parse `conversationHistoryJson` (if not null/empty) into a list of messages structured as `{ 'role': isAi ? 'assistant' : 'user', 'content': [{ 'type': 'input_text', 'text': msg['content'] }] }`. Pass this history list and `projectSnapshotContext?.coreFiles` to `GenericPromptRequestPayload`. Adjust `_composePromptWithSnapshot` so that if `coreFiles` are used, it only appends the notes, `testsSnapshot`, and `assetsSnapshot` to the text prompt, avoiding duplication of the core files.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - In `GeminiDataSource.genericPrompt`, update the logic handling `projectSnapshotContext`. If `coreFiles` is not null, iterate through it and add each file as a distinct text part (`GeminiRequestPayload.textPart('// file: ${file.filePath}\n${file.content}')`) to the `extraParts` list, rather than relying solely on `toPromptText()`. Also, manually append notes, `testsSnapshot`, and `assetsSnapshot` as distinct text parts if they are present.
