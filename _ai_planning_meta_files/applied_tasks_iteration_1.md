# Applied tasks report

- Applied tasks: 12
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/models/conversation.dart
  - Create Conversation/ConversationEntry models with id, createdAt, originalPrompt, entries (timestamp/label/content/rawJson) plus serialization helpers and computed counts for UI badges.
- lib/modules/code_assistant_page/utils/conversation_manager.dart
  - Implement ConversationManager to create conversations, append user/AI entries, store under _ai_planning_meta_files/conversation_{id}/, load summaries (counts, last prompt), and provide a method to build conversation JSON list for Gemini context.
- lib/modules/code_assistant_page/widgets/conversations_selector.dart
  - Build ConversationsSelector widget to render selected conversation references (id, prompt/answer count, remove X) and emit add/remove events; place it near ContextImagesSelector UI.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Update AiCodeAssistantPage to maintain selected conversation references, wire ConversationsSelector, and pass conversation context into generic prompt flow; show a Gemini-only unavailable banner when provider is OpenAI.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Update JobResultViewer to show a “Respond to result” button for successful Generic Assistant jobs; button should add the related conversation ID to the page’s conversation context list.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Extend AiDataSource.genericPrompt signature to accept conversation context (JSON list or serialized string) and optional project snapshot context parts for Gemini, defaulting to empty for OpenAI.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Update GeminiDataSource.genericPrompt to include conversation history objects as additional content parts (text part with JSON list) and to treat project snapshot as a separate part; ensure snapshot is included once and later conversation entries include a placeholder note when snapshot omitted.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Refactor OpenAiDataSource.genericPrompt to keep current snapshot-in-prompt behavior but move snapshot concatenation inside OpenAI data source implementation; ignore conversation context there and show UI banner instead.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
  - Adjust SimpleTextResult creation for generic assistant so fileName includes conversationId + answerId and writes to _ai_planning_meta_files/conversation_{id}/answer_{answerId}.md; include original prompt in conversation persistence.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
  - Add rawJson field to PersistableResult and ensure filesToPersist includes _raw.json when present; update all result constructors to accept rawJson optionally.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
  - Create FailedJobResult that extends PersistableResult, stores error message and rawJson, and persists _raw.json (and optionally error.txt/summary.md) so error jobs are viewable.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Update AiCodeJobManager._run to capture errors into FailedJobResult, set job.result even on error, and allow JobList/JobResultViewer to open error results; ensure raw JSON for failed API calls is preserved.
