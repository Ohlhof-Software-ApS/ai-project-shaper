Create Conversation/ConversationEntry models with id, createdAt, originalPrompt, entries (timestamp/label/content/rawJson) plus serialization helpers and computed counts for UI badges.

Implement ConversationManager to create conversations, append user/AI entries, store under _ai_planning_meta_files/conversation_{id}/, load summaries (counts, last prompt), and provide a method to build conversation JSON list for Gemini context.

Build ConversationsSelector widget to render selected conversation references (id, prompt/answer count, remove X) and emit add/remove events; place it near ContextImagesSelector UI.

Update AiCodeAssistantPage to maintain selected conversation references, wire ConversationsSelector, and pass conversation context into generic prompt flow; show a Gemini-only unavailable banner when provider is OpenAI.

Update JobResultViewer to show a “Respond to result” button for successful Generic Assistant jobs; button should add the related conversation ID to the page’s conversation context list.

Extend AiDataSource.genericPrompt signature to accept conversation context (JSON list or serialized string) and optional project snapshot context parts for Gemini, defaulting to empty for OpenAI.

Update GeminiDataSource.genericPrompt to include conversation history objects as additional content parts (text part with JSON list) and to treat project snapshot as a separate part; ensure snapshot is included once and later conversation entries include a placeholder note when snapshot omitted.

Refactor OpenAiDataSource.genericPrompt to keep current snapshot-in-prompt behavior but move snapshot concatenation inside OpenAI data source implementation; ignore conversation context there and show UI banner instead.

Adjust SimpleTextResult creation for generic assistant so fileName includes conversationId + answerId and writes to _ai_planning_meta_files/conversation_{id}/answer_{answerId}.md; include original prompt in conversation persistence.

Add rawJson field to PersistableResult and ensure filesToPersist includes _raw.json when present; update all result constructors to accept rawJson optionally.

Create FailedJobResult that extends PersistableResult, stores error message and rawJson, and persists _raw.json (and optionally error.txt/summary.md) so error jobs are viewable.

Update AiCodeJobManager._run to capture errors into FailedJobResult, set job.result even on error, and allow JobList/JobResultViewer to open error results; ensure raw JSON for failed API calls is preserved.