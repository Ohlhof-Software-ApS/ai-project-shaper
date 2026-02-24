# Applied tasks report

- Applied tasks: 14
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/models/conversation.dart
  - Define ConversationEntry/Conversation models with timestamps, labels, content, and metadata (e.g., snapshotIncluded, snapshotOmittedNote), plus JSON serialization helpers used for Gemini context and persistence.
- lib/modules/code_assistant_page/utils/conversation_manager.dart
  - Implement ConversationManager singleton: create/start conversation IDs, append user/AI entries, persist each entry under `_ai_planning_meta_files/conversation_{id}/`, load conversation by ID, build JSON list context string, and manage a selected conversation ID list (ValueNotifier) for UI.
- lib/modules/code_assistant_page/widgets/conversations_selector.dart
  - Create ConversationsSelector widget that renders selected conversation references (id + counts), includes a remove “X,” and binds to ConversationManager’s selected IDs notifier.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Update AiCodeAssistantPage to render ConversationsSelector near ContextImagesSelector, wire the respond-to-result flow by listening to ConversationManager, enforce Gemini-only availability (show an “unavailable” banner when OpenAI is selected with conversation refs), and pass conversation context + (Gemini) project snapshot context into Ask Generic Assistant.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Add a “Respond to result” action in JobResultViewer for Generic Assistant results; on click, register the conversation ID with ConversationManager and show a confirmation snack; only show when result contains conversation metadata.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Extend AiDataSource.genericPrompt signature to accept optional conversation context and snapshot context; update call sites accordingly (including plan to pass useGoogleSearch).
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - In GeminiDataSource, add conversation JSON list as a dedicated extraPart, add project snapshot as a distinct context part (when granted), and include the “snapshot omitted” note in the conversation history when not re-sending it; set rawJson on results by jsonEncoding the full API response map.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - In OpenAiDataSource, move the project snapshot concatenation logic into the data source (e.g., buildGenericPromptInput), ignore conversation context (Gemini-only), and set rawJson on all successful results by jsonEncoding the response map.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
  - Update SimpleTextResult (or create a GenericAssistantResult if preferred) to include conversationId + answerId metadata and to persist responses under `_ai_planning_meta_files/conversation_{id}/answer_{answerId}.md` instead of `answer.md`, while still writing content for result viewer.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
  - Implement FailedJobResult (PersistableResult) that writes an error summary and `_raw.json` for unsuccessful API calls; include minimal markdown explaining failure.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
  - Add rawJson support to PersistableResult (optional field) and update saveToDisk to emit `_raw.json` when present (including for success cases), without breaking existing file persistence.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
  - Extend AiApiException to carry rawResponseBody; ensure API client errors populate this field so FailedJobResult can persist it.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Update AiCodeJobManager error handling: on AiApiException with rawResponseBody, create and save a FailedJobResult, set job.result, and mark status=error so results are still viewable.
- lib/modules/code_assistant_page/widgets/job_list.dart
  - Update JobList to allow opening results for error jobs when job.result is PersistableResult (e.g., FailedJobResult) and ensure JobResultViewer displays `_raw.json` from persisted files.
