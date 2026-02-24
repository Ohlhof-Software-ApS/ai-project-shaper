# Applied tasks report

- Applied tasks: 16
- Created files: 1
  - lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart

## Details by file
- lib/modules/code_assistant_page/models/conversation.dart
  - Create ConversationMessage (timestamp, role, text) and Conversation (id, messages, hasProvidedProjectSnapshot) models with toJson and fromJson.
- lib/modules/code_assistant_page/utils/conversation_manager.dart
  - Implement ConversationManager with save(Conversation) and load(String id) methods targeting `{currentGlobalEditorRootPath}/_ai_planning_meta_files/conversation_{id}/conversation.json`.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Update AiDataSource.genericPrompt signature to include `{Conversation? conversation, String? projectSnapshot}`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
  - Update GeminiRequestPayload to accept `List<Map<String, dynamic>>? history`. In toJson(), prepend `history` to the `contents` list before adding the current user prompt.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Update GeminiDataSource.genericPrompt to map `conversation.messages` to the new `history` parameter, inject `projectSnapshot` as a text part if provided, and pass `jsonEncode(resp)` as `rawJson` to SimpleTextResult.fromJson.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Update OpenAiDataSource.genericPrompt to return an error SimpleTextResult if `conversation` is provided. If `projectSnapshot` is provided, concatenate it to the prompt. Update all execution methods to capture and pass `rawJson`.
- lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
  - Update BlackForestDatasourceImpl to match the new `genericPrompt` signature (throwing UnimplementedError).
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
  - Add `final String? rawJson;` to PersistableResult. Create `Map<String, String> getFilesToPersistWithRaw()` that includes `_raw.json` if present. Use it in `saveToDisk`.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart
  - Update all PersistableResult subclasses (CodeUpdateResult, CodePlanResult, etc.) to accept `String? rawJson` in their constructors and `fromJson` factories, passing it to `super`.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
  - Update SimpleTextResult to include `String? conversationId` and `String? answerId`. If `conversationId` is present, override `filesToPersist()` to return `_ai_planning_meta_files/conversation_$conversationId/answer_$answerId.md`.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
  - Update AiApiException to include a `final String? rawResponse;` field. Update GeminiApiClient and OpenAiDataSource to pass `res.body` to the exception constructor.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
  - Create FailedJobResult extending PersistableResult that takes `errorText` and `rawJson`. Its `filesToPersist` should return `{'error.md': errorText}`.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Update AiCodeJobManager._run catch block: If the caught error is AiApiException and `rawResponse` is not null, assign a new FailedJobResult to `job.result` and call `saveToDisk`, while keeping `job.status = JobStatus.error`.
- lib/modules/code_assistant_page/widgets/job_list.dart
  - Update JobList to allow `canOpen` to be true if `job.status == JobStatus.error && job.result != null`. Make sure tapping opens JobResultViewer.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Add `_activeConversation` to AiCodeAssistantPage state. Render a dismissible badge near ContextImagesSelector showing ID and message count. Update Ask Generic Assistant to conditionally create/update the conversation and fetch snapshots.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Update JobResultViewer: Accept an `onRespondToConversation(String)` callback. If viewing a SimpleTextResult with a `conversationId`, render a 'Respond to this result' button that invokes the callback and pops the dialog.
