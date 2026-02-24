Create `Conversation` and `ConversationMessage` models. `Conversation` should have an `id` and a list of `messages`. `ConversationMessage` needs `timestamp`, `role`, and `text`. Provide `toJson` and `fromJson` serialization.

Create a `ConversationManager` singleton extending `ChangeNotifier`. It should hold an `activeConversation` and provide methods to `setActiveConversation(String id, String projectRoot)` which loads from disk, `clearActiveConversation()`, and `saveConversation(Conversation conv, String projectRoot)` which persists to `{projectRoot}/_ai_planning_meta_files/conversation_{id}/conversation.json`.

Update `AiDataSource` interface for `genericPrompt` to accept `Conversation? conversation` and `String? projectSnapshot` as optional named parameters.

Update `GeminiRequestPayload` to accept `List<Map<String, dynamic>>? history`. In `toJson`, prepend the history maps to the `contents` list before the new input text.

Update `GeminiDataSource.genericPrompt`. Map the `conversation` messages to Gemini's history format (using roles 'user' and 'model'). If `projectSnapshot` is provided, append it as an extra text part in `extraParts`. Capture the HTTP response, re-encode it as a string, and assign it to the `rawJsonResponse` property of the returned `SimpleTextResult`.

Update `OpenAiDataSource.genericPrompt` to throw an `UnsupportedError` if `conversation` is not null. If `projectSnapshot` is provided, format it into the prompt string as it used to be. Update `_executePayload` to capture the HTTP response string and assign it to `rawJsonResponse` for all returned results.

Add `String? rawJsonResponse` to the abstract `PersistableResult`. Create a `getFilesToPersist()` method that calls the abstract `filesToPersist()`. If `rawJsonResponse` is not null, derive a unique filename (e.g., replace the extension of the first file with `_raw.json`) and add the raw JSON string to the map. Update `saveToDisk` to iterate over `getFilesToPersist()` instead of `filesToPersist()`.

Update `ImageResult.saveToDisk` to check if `rawJsonResponse` is not null, and if so, write a `response_raw.json` file in the same output directory.

Update `AiApiException` and its subclasses to accept an optional `String? rawResponse`. Update `GeminiApiClient`, `OpenAiDataSource`, and `BlackForestApiClient` to pass the `res.body` to the exceptions when throwing them.

Implement `FailedJobResult` extending `PersistableResult`. It should take an `errorMessage` and return a map containing `error.txt` with the message.

Update `AiCodeJobManager._run`. Add a `catch (e)` block that specifically checks for `AiApiException`. Create a `FailedJobResult`, assign the exception's `rawResponse` to it, set the job's result to this failed result, set status to `JobStatus.error`, and call `saveToDisk` on it to ensure persistence.

Update the `canOpen` logic in `JobList` to allow opening the `JobResultViewer` if `j.status == JobStatus.error` AND `j.result` is not null, enabling users to view failed jobs.

Update `SimpleTextResult` to include an optional `conversationId` property. Ensure it's included in `toJson` and `fromJson`.

In `AiCodeAssistantPage`, wrap the Generic Assistant area with a `ListenableBuilder` listening to `ConversationManager.instance`. Display an active conversation chip with message counts and a close button. If an active conversation exists and OpenAI is selected, show an orange warning banner. Update the 'Ask Generic Assistant' button logic: extract the project snapshot logic, pass the snapshot and active conversation to the generator, append a '[omitted]' note to the user prompt if snapshot was used, save the updated conversation via `ConversationManager`, and return a rebuilt `SimpleTextResult` with the new conversational file path and ID.

In `JobResultViewer`, add an `IconButton` (Icons.reply) to the AppBar actions if `_currentJob.type == JobType.generic` and `_currentJob.result` is a `SimpleTextResult` with a `conversationId`. On pressed, call `ConversationManager.instance.setActiveConversation` and pop the viewer.