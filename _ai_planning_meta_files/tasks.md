Define Conversation/ConversationItem models with fields: id, createdAt, items list, prompt/answer counts, flags for grantProjectAccess and snapshotIncludedOnce; include serialization for persistence under kPlanningMetaDir/conversation_{id}.

Implement ConversationManager to create conversations for Ask Generic Assistant, append user prompt + AI answer entries with timestamps/labels, compute counts, and persist each entry + a conversation index JSON into the conversation folder.

Create a ConversationsSelector widget (UI similar to ContextImagesSelector) to display selected conversation references with id + counts + remove action; hook it into the page near context images.

Add a Respond button in JobResultViewer for Generic Assistant jobs only; on click, add the job’s conversation ID into the ConversationsSelector list (or show ‘Unavailable for OpenAI’ banner when provider is OpenAI).

Refactor AiCodeAssistantPage state to track selected conversation references; ensure Ask Generic Assistant uses those conversation IDs to build conversation history JSON context for Gemini requests.

Extend AiDataSource.genericPrompt to accept optional conversationHistory list + optional snapshotContext object; implement for Gemini only and keep OpenAI path unchanged.

Update GeminiDataSource.genericPrompt to build extraParts that include: (a) context images, (b) conversation history JSON list, (c) a separate project snapshot part when grant access is enabled the first time, and add an explicit note in subsequent prompts that snapshot was already provided.

Move the current ‘grant project access’ snapshot concatenation logic into OpenAiDataSource.genericPrompt and remove it from AiCodeAssistantPage so shared UI logic doesn’t mix snapshots into prompt for Gemini.

Update SimpleTextResult (or introduce a new result class) so Generic Assistant answers are saved as answer_{conversationId}_{answerId}.md and are stored in _ai_planning_meta_files/conversation_{conversationId}/ rather than the default answer.md.

Add rawJson field to PersistableResult and update all result types to optionally include '_raw.json' file in filesToPersist() when rawJson is available.

Create FailedJobResult that only persists '_raw.json' (or error payload), and is used when API calls fail so failed jobs are still clickable.

Update AiCodeJobManager to set job.result to FailedJobResult on API errors, keep status=error, and allow result persistence.

Update JobList to allow onOpenResults for failed jobs when result is PersistableResult, and show a distinct badge/tooltip for error jobs with raw JSON available.

Update JobResultViewer to include _raw.json in the file list and render it as plain text/JSON, regardless of success or error status.