### Implementation Plan

I have split your two distinct plan requests into clear, actionable segments that cover conversation history management and raw JSON persistence for successful and failed jobs.

#### 1. Respond to Result (Conversation History)
- **Models & Persistence**: I will create `Conversation` and `ConversationMessage` models alongside a `ConversationManager` to serialize state to the `_ai_planning_meta_files/conversation_{id}/` directory.
- **Assistant Page Integration**: A new state variable `_activeConversation` will be tracked in `AiCodeAssistantPage`. A dismissible badge will appear near the context images when a conversation is active. The "Ask Generic Assistant" logic will be refactored to conditionally fetch the project snapshot (only if not previously provided in the active conversation) and pass the conversation object to the `AiDataSource`.
- **Data Source Adaptation**: The `AiDataSource` interface will be updated to accept `conversation` and `projectSnapshot`. 
  - In `GeminiDataSource`, the `GeminiRequestPayload` will be expanded to accept a message history array, ensuring alternating user/model roles are sent to the API. The snapshot will be injected as a text part before the user prompt.
  - `OpenAiDataSource` will simply reject conversation objects with a polite Markdown error response, as requested, while still supporting the `projectSnapshot` concatenation.
- **Result Routing & Viewer**: `SimpleTextResult` will be updated to include `conversationId` and `answerId`, changing its `filesToPersist` behavior to target the conversation folder. `JobResultViewer` will detect this and show a "Respond to this result" button, which triggers a callback to reload the conversation in the main view.

#### 2. Raw JSON String & Failed Job Results
- **PersistableResult Enhancements**: The base class `PersistableResult` will get a `rawJson` property and a `getFilesToPersistWithRaw()` method that automatically injects `_raw.json` into the output files map. All concrete result classes will be updated to pass `rawJson` to the super constructor.
- **Data Source Capture**: In all `AiDataSource` implementations, the full decoded response map will be re-encoded to a string and passed to the `fromJson` factories as `rawJson`.
- **Failed Job Handling**: I will update `AiApiException` to store the raw HTTP response body. A new `FailedJobResult` class will be created. `AiCodeJobManager` will be updated to catch these exceptions, instantiate a `FailedJobResult` with the raw JSON, persist it, and keep the job status as `error`. Finally, `JobList` will allow users to open error jobs if they have an attached result.
