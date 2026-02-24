I have broken down your request into two main feature tracks:

### 1. Respond to Result (Conversations for Generic Assistant)
To support a chronological conversation history, we need to introduce a `Conversation` model and a persistence manager to load and save conversations to `_ai_planning_meta_files/conversation_{id}/`. The `AiDataSource` interface will be expanded so `genericPrompt` accepts a `Conversation` object and a separate `projectSnapshot` string. 

For **Gemini**, the data source will map the conversation history to the `contents` array with `user` and `model` roles. The `projectSnapshot` will be injected as a distinct text part if provided. For **OpenAI**, since conversations are not supported yet, it will return a graceful error message as a result if a conversation is passed. The snapshot logic will be moved out of the UI into the `OpenAiDataSource` where it concatenates the snapshot to the prompt.

The UI will be updated to hold an `_activeConversation` state, display it near the context images, and provide a 'Respond to this' button inside the `JobResultViewer` to resume a thread.

### 2. Raw JSON Persistence
To persist the raw server response, we will add a `rawJson` property to the `PersistableResult` base class. We will modify the base class so that it automatically injects `_raw.json` into the file map. Data sources will be updated to capture the full HTTP response map, run `jsonEncode()` on it, and pass it down to the `fromJson` constructors of all result models.

These changes ensure full traceability of AI outputs while establishing a solid foundation for multi-turn chats.