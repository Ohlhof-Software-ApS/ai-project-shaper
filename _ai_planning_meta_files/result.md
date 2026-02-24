# Review Report

I reviewed the provided codebase with focus on the AI snapshot/context pipeline, OpenAI/Gemini request payloads, and generic prompt flows. I inspected the models, snapshot builder, request payloads, and data sources that coordinate conversation history and project file inclusion.

## Acceptance Criteria Assessment

### 1) `ProjectFile` class exists in `models/project_snapshot_context.dart` and contains `filePath` and `content`.
**Status: Met.**
- File: `lib/modules/code_assistant_page/models/project_snapshot_context.dart`
- The `ProjectFile` class is defined with `filePath` and `content` fields and a const constructor.

### 2) `ProjectSnapshotContext` includes `coreFiles` of type `List<ProjectFile>?`.
**Status: Met.**
- File: `lib/modules/code_assistant_page/models/project_snapshot_context.dart`
- `ProjectSnapshotContext` declares `final List<ProjectFile>? coreFiles;` and uses it in `hasSnapshotContent` and `_coreSnapshotText()`.

### 3) `ProjectSnapshotBuilder.buildStructuredCoreSnapshot` accurately parses the project directory and returns a populated list of `ProjectFile`s.
**Status: Met.**
- File: `lib/modules/code_assistant_page/utils/project_snapshot_builder.dart`
- `buildStructuredCoreSnapshot` traverses the core project folder, filters dev/metadata paths, checks allowed extensions, cleans file content, and returns a `List<ProjectFile>` populated with `filePath` + cleaned `content`.

### 4) `OpenAiRequestPayload.toJson()` correctly structures the `input` array, incorporating `conversationHistory` and generating `input_file` content types for each `ProjectFile`.
**Status: Met.**
- File: `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart`
- `toJson()` builds `contentItems` with `input_text` for the prompt, appends `input_file` items for each `ProjectFile`, appends images, and then constructs `input` with optional `conversationHistory` plus the current user message.

### 5) `GenericPromptRequestPayload` successfully forwards conversation history and project files to the base class.
**Status: Met.**
- File: `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart`
- `GenericPromptRequestPayload` constructor passes `conversationHistory` and `projectFiles` to `OpenAiRequestPayload`.

### 6) `OpenAiDataSource.genericPrompt` parses the raw `conversationHistoryJson` into the correct `{role: ..., content: [...]}` format.
**Status: Met.**
- File: `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart`
- `genericPrompt` decodes the JSON list and maps each message into `{role: 'assistant'|'user', content: [{type: 'input_text', text: ...}]}`.

### 7) `OpenAiDataSource.genericPrompt` prevents core code files from being duplicated in the text prompt if they are already supplied as `input_file` parts.
**Status: Met.**
- File: `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart`
- `_composePromptWithSnapshot` avoids appending the core file snapshot string when `coreFiles` are present. It only adds notes/tests/assets as extra context, while the actual code files are supplied via `input_file` parts in `OpenAiRequestPayload`.

### 8) `GeminiDataSource.genericPrompt` inserts `coreFiles` as individual text parts into `extraParts` when available.
**Status: Met.**
- File: `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart`
- When `projectSnapshotContext.coreFiles` is present, it loops each file and appends a separate text part (`// file: ...\n...`) to `extraParts`.

## Summary
All acceptance criteria are fully met by the current implementation. The snapshot model, snapshot builder, OpenAI request payload structure, and generic prompt data-source logic align with the required behavior, including correct conversation history handling and non-duplication of core files.

