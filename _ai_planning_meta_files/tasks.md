Define ConversationEntry/Conversation models with timestamps, labels, content, and metadata (e.g., snapshotIncluded, snapshotOmittedNote), plus JSON serialization helpers used for Gemini context and persistence.

Implement ConversationManager singleton: create/start conversation IDs, append user/AI entries, persist each entry under `_ai_planning_meta_files/conversation_{id}/`, load conversation by ID, build JSON list context string, and manage a selected conversation ID list (ValueNotifier) for UI.

Create ConversationsSelector widget that renders selected conversation references (id + counts), includes a remove “X,” and binds to ConversationManager’s selected IDs notifier.

Update AiCodeAssistantPage to render ConversationsSelector near ContextImagesSelector, wire the respond-to-result flow by listening to ConversationManager, enforce Gemini-only availability (show an “unavailable” banner when OpenAI is selected with conversation refs), and pass conversation context + (Gemini) project snapshot context into Ask Generic Assistant.

Add a “Respond to result” action in JobResultViewer for Generic Assistant results; on click, register the conversation ID with ConversationManager and show a confirmation snack; only show when result contains conversation metadata.

Extend AiDataSource.genericPrompt signature to accept optional conversation context and snapshot context; update call sites accordingly (including plan to pass useGoogleSearch).

In GeminiDataSource, add conversation JSON list as a dedicated extraPart, add project snapshot as a distinct context part (when granted), and include the “snapshot omitted” note in the conversation history when not re-sending it; set rawJson on results by jsonEncoding the full API response map.

In OpenAiDataSource, move the project snapshot concatenation logic into the data source (e.g., buildGenericPromptInput), ignore conversation context (Gemini-only), and set rawJson on all successful results by jsonEncoding the response map.

Update SimpleTextResult (or create a GenericAssistantResult if preferred) to include conversationId + answerId metadata and to persist responses under `_ai_planning_meta_files/conversation_{id}/answer_{answerId}.md` instead of `answer.md`, while still writing content for result viewer.

Implement FailedJobResult (PersistableResult) that writes an error summary and `_raw.json` for unsuccessful API calls; include minimal markdown explaining failure.

Add rawJson support to PersistableResult (optional field) and update saveToDisk to emit `_raw.json` when present (including for success cases), without breaking existing file persistence.

Extend AiApiException to carry rawResponseBody; ensure API client errors populate this field so FailedJobResult can persist it.

Update AiCodeJobManager error handling: on AiApiException with rawResponseBody, create and save a FailedJobResult, set job.result, and mark status=error so results are still viewable.

Update JobList to allow opening results for error jobs when job.result is PersistableResult (e.g., FailedJobResult) and ensure JobResultViewer displays `_raw.json` from persisted files.