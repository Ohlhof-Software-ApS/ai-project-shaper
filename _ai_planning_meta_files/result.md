### Implementation Plan: Respond to Result & Raw JSON Persistence

I have structured the implementation into two main areas based on your plan comments.

#### 1. Respond to Result (Ask Generic Assistant)
To support multi-turn conversations for the generic assistant:
*   **Data Models:** We will introduce a `Conversation` model that holds a list of `ConversationMessage` objects. Each message tracks the prompt/response, timestamps, and a flag indicating if a project snapshot was included.
*   **Persistence:** A new `ConversationManager` will handle saving and loading these conversations to `_ai_planning_meta_files/conversation_{id}`.
*   **UI Updates:** The main page will maintain an `_activeConversation` state. When active, it displays a dismissible overview chip. We will add a "Respond to Result" button in the `JobResultViewer` (visible only for `JobType.generic`). Clicking it instantiates or updates a conversation and sets it as active.
*   **AI Data Source Refactoring:** We will alter the `genericPrompt` method signature across the AI interfaces to accept `projectSnapshot` and `Conversation` parameters. 
    *   **Gemini** will translate the `Conversation` into a multi-turn history. Crucially, it will scrub massive project snapshots from previous turns, leaving a lightweight placeholder note to conserve tokens. The current snapshot will be appended as a distinct content part.
    *   **OpenAI** will handle the `projectSnapshot` internally by concatenating it to the prompt text. Since multi-turn isn't supported for OpenAI yet, the "Ask Generic Assistant" button will be disabled (or show a warning banner) if OpenAI is selected while a conversation is active.
*   **Output Naming:** `SimpleTextResult` will be updated to save outputs sequentially using the pattern `answer_{conversation_id}_{message_id}.md`.

#### 2. Raw JSON and Failed Job Introspection
To ensure maximum visibility into API responses:
*   **Raw Response Capture:** We will update `AiApiException` to accept an optional `rawResponse` string. API clients (`GeminiApiClient`, `OpenAiDataSource`) will pass the raw `res.body` into exceptions and successful result objects.
*   **PersistableResult Update:** A `String? rawJson` field will be added to the base `PersistableResult`. The `filesToPersist()` method will be updated to output `_raw.json` whenever this data is available. All child classes will be updated to accept and pass this data.
*   **Failed Jobs:** A new `FailedJobResult` class will be created. In `AiCodeJobManager`, if a caught exception contains a `rawResponse`, we will instantiate a `FailedJobResult` and assign it to the job, leaving the status as `error`. `JobList` will be updated to allow opening the `JobResultViewer` for failed jobs that possess a result.