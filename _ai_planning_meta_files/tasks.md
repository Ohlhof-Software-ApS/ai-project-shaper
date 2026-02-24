Create ConversationMessage (timestamp, role, text) and Conversation (id, messages, hasProvidedProjectSnapshot) models with toJson and fromJson.

Implement ConversationManager with save(Conversation) and load(String id) methods targeting `{currentGlobalEditorRootPath}/_ai_planning_meta_files/conversation_{id}/conversation.json`.

Update AiDataSource.genericPrompt signature to include `{Conversation? conversation, String? projectSnapshot}`.

Update GeminiRequestPayload to accept `List<Map<String, dynamic>>? history`. In toJson(), prepend `history` to the `contents` list before adding the current user prompt.

Update GeminiDataSource.genericPrompt to map `conversation.messages` to the new `history` parameter, inject `projectSnapshot` as a text part if provided, and pass `jsonEncode(resp)` as `rawJson` to SimpleTextResult.fromJson.

Update OpenAiDataSource.genericPrompt to return an error SimpleTextResult if `conversation` is provided. If `projectSnapshot` is provided, concatenate it to the prompt. Update all execution methods to capture and pass `rawJson`.

Update BlackForestDatasourceImpl to match the new `genericPrompt` signature (throwing UnimplementedError).

Add `final String? rawJson;` to PersistableResult. Create `Map<String, String> getFilesToPersistWithRaw()` that includes `_raw.json` if present. Use it in `saveToDisk`.

Update all PersistableResult subclasses (CodeUpdateResult, CodePlanResult, etc.) to accept `String? rawJson` in their constructors and `fromJson` factories, passing it to `super`.

Update SimpleTextResult to include `String? conversationId` and `String? answerId`. If `conversationId` is present, override `filesToPersist()` to return `_ai_planning_meta_files/conversation_$conversationId/answer_$answerId.md`.

Update AiApiException to include a `final String? rawResponse;` field. Update GeminiApiClient and OpenAiDataSource to pass `res.body` to the exception constructor.

Create FailedJobResult extending PersistableResult that takes `errorText` and `rawJson`. Its `filesToPersist` should return `{'error.md': errorText}`.

Update AiCodeJobManager._run catch block: If the caught error is AiApiException and `rawResponse` is not null, assign a new FailedJobResult to `job.result` and call `saveToDisk`, while keeping `job.status = JobStatus.error`.

Update JobList to allow `canOpen` to be true if `job.status == JobStatus.error && job.result != null`. Make sure tapping opens JobResultViewer.

Add `_activeConversation` to AiCodeAssistantPage state. Render a dismissible badge near ContextImagesSelector showing ID and message count. Update Ask Generic Assistant to conditionally create/update the conversation and fetch snapshots.

Update JobResultViewer: Accept an `onRespondToConversation(String)` callback. If viewing a SimpleTextResult with a `conversationId`, render a 'Respond to this result' button that invokes the callback and pops the dialog.