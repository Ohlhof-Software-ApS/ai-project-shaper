I have broken down your plans into two distinct features: **Conversation Context for Generic Assistant** and **Raw JSON Storage & Failed Job Inspection**.

### 1. Conversation Context for Generic Assistant
To achieve this, we need a formal `Conversation` and `ConversationMessage` model, managed by a new `ConversationManager` singleton that handles persistence to the `_ai_planning_meta_files` directory. The `AiDataSource` interface will be updated to accept a `Conversation?` object and a distinct `projectSnapshot` string. Gemini will pack the conversation into its multi-turn `history` format and treat the snapshot as an isolated context part, reducing prompt bloat. OpenAI will throw an unsupported error if a conversation is provided, which is paired with a UI banner warning the user to switch to Gemini when a conversation is active.

In the `JobResultViewer`, a "Respond" button will be displayed for Generic Assistant results. Clicking it registers the `conversationId` in the `ConversationManager`, and the main page will reflect this active state using a dismissible chip showing the message counts.

### 2. Raw JSON Storage & Failed Job Inspection
The goal here is to provide full transparency into what the APIs return, even when they fail. We will introduce an optional `String? rawJsonResponse` to the abstract `PersistableResult`. A new `getFilesToPersist()` method will automatically inject a `*_raw.json` file into the payload being saved to disk. All API clients (Gemini, OpenAI, BlackForest) will be updated to capture their successful HTTP responses, re-encode them, and attach them to the result objects.

For failed requests, we will update `AiApiException` to capture the raw HTTP body. The `AiCodeJobManager` will catch these exceptions and wrap them in a new `FailedJobResult`. Since `FailedJobResult` extends `PersistableResult`, the Job List will allow users to click on failed jobs to inspect both the error message and the raw JSON in the Job Result Viewer.