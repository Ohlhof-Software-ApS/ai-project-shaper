Create a new file `conversation.dart` with two models: `ConversationMessage` and `Conversation`.
`ConversationMessage` should have properties: `DateTime timestamp`, `String role` (either 'user' or 'model'), and `String text`.
`Conversation` should have properties: `String id`, `List<ConversationMessage> messages`, and `bool hasProvidedProjectSnapshot`.
Implement `toJson()` and `fromJson()` for both classes.

Create a new file `conversation_manager.dart` with a `ConversationManager` class. Implement methods to save and load `Conversation` objects to/from the disk. The storage path must be `{currentGlobalEditorRootPath}/$kPlanningMetaDir/conversation_{conversation.id}/conversation.json`. Ensure directories are created if they do not exist.

Update the `AiDataSource` interface in `ai_data_source.dart`.
Change `genericPrompt` to accept two new optional parameters: `Conversation? conversation` and `String? projectSnapshot`.
Update all implementations of `AiDataSource` to match this new signature.

Update `GeminiDataSource.genericPrompt` to handle the new parameters.
If `conversation` is provided, map its messages into the Gemini `contents` payload list using the appropriate roles ('user' or 'model').
Append the new `prompt` as a 'user' message at the end of the `contents` list.
If `projectSnapshot` is provided, add it as a separate text part inside the final user message (before the actual prompt text).

Update `OpenAiDataSource.genericPrompt` to handle the new parameters.
If `conversation` is provided (not null), immediately return a `SimpleTextResult` containing a Markdown error message explaining that conversation history is only supported for Gemini and the user should switch providers.
If `projectSnapshot` is provided, concatenate it to the end of the `prompt` string (with proper spacing) before creating the payload, effectively moving the snapshot concatenation logic out of the UI.

Update the `PersistableResult` base class.
Add a `final String? rawJson;` property and update the constructor to accept it.
Add a concrete method `Map<String, String> getFilesToPersistWithRaw()` that calls the abstract `filesToPersist()`. If `rawJson` is not null, add `'_raw.json': rawJson!` to the map and return it.
Update `saveToDisk` in `PersistableResult` to use `getFilesToPersistWithRaw()` instead of `filesToPersist()`.
Update all subclass constructors (CodeUpdateResult, CodePlanResult, etc.) and their `fromJson` factories to accept and pass `String? rawJson` to `super`.

Update `SimpleTextResult` to support conversation output paths.
Add `String? conversationId` and `String? answerId` properties.
In its `filesToPersist()` method, if `conversationId` is provided, return `{ '$kPlanningMetaDir/conversation_$conversationId/answer_${answerId ?? DateTime.now().millisecondsSinceEpoch}.md': content }`. Otherwise, return the default fileName.

Update `AiCodeAssistantPage` UI and logic.
Add a `Conversation? _activeConversation` state variable.
Add a small UI widget near the `ContextImagesSelector` that displays the active conversation ID and message count, along with an 'X' icon button to clear it.
In the 'Ask Generic Assistant' button onPressed:
- Stop prepending the snapshot to the prompt string.
- Instead, generate the snapshot if `_grantProjectAccess` is true AND `_activeConversation?.hasProvidedProjectSnapshot` is not true.
- If `_activeConversation` is null, create a new `Conversation` with a generated ID.
- Pass `conversation: _activeConversation` and `projectSnapshot: snapshot` to the generator.
- On success, add the prompt and answer to the conversation, update `hasProvidedProjectSnapshot` if a snapshot was sent, and save it via `ConversationManager`.

Update `JobResultViewer` to allow responding to results.
Update the `open()` method and constructor to accept an optional callback `void Function(String conversationId)? onRespondToConversation`.
In `_buildViewer`, if the current file is Markdown and the job result is a `SimpleTextResult` that has a `conversationId`, render an `ElevatedButton.icon` with the label 'Respond to this result' at the top or bottom of the view.
When clicked, invoke the callback with the `conversationId` and close the viewer using `Navigator.of(context).pop()`.
In `AiCodeAssistantPage`, pass this callback to `JobResultViewer.open`. The callback should load the conversation using `ConversationManager` and set it as `_activeConversation`.

Update `OpenAiDataSource` to capture raw JSON.
In `_executePayload`, `rateImage`, `genericPrompt`, and other methods returning a result, capture the full decoded `resp` map.
Encode it back to a string using `jsonEncode(resp)`.
Pass this raw string into the `fromJson` factories of the respective result classes (e.g., `CodePlanResult.fromJson(jsonOut, rawJson: rawString)`).

Update `GeminiDataSource` to capture raw JSON.
In all methods returning a result (e.g., `continueCode`, `genericPrompt`, `planImplementation`), capture the full `resp` map returned by `_client.generateContent`.
Encode it back to a string using `jsonEncode(resp)`.
Pass this string to the `.fromJson` factories of the respective result classes.