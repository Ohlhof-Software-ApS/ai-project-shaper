# Applied tasks report

- Applied tasks: 17
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/models/conversation.dart
  - Create `Conversation` and `ConversationMessage` models. `ConversationMessage` must include `timestamp`, `label` ('user prompt', 'ai {model} answer'), `content`, and a boolean `hadProjectSnapshot`.
- lib/modules/code_assistant_page/utils/conversation_manager.dart
  - Implement `ConversationManager` to handle saving and loading `Conversation` objects to/from the `_ai_planning_meta_files/conversation_{id}` directory. Provide methods to add new messages to a conversation.
- lib/modules/code_assistant_page/utils/job_models.dart
  - Update the `GenerationJob` model to include an optional `conversationId` property. This allows jobs to be linked back to their parent conversation.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In `AiCodeAssistantPage`, introduce a `Conversation? _activeConversation` state variable. Render a small dismissible chip/banner near the Context Images selector showing the active conversation ID and length (e.g., 'Conversation 123 (3 prompts, 3 answers) ✕').
  - In `AiCodeAssistantPage`, wrap the 'Ask Generic Assistant' button logic. If `_activeConversation` is present and the selected provider is OpenAI, disable the button and display a warning banner indicating that conversations are currently only supported for Gemini. Pass the active conversation into the generic generator if Gemini is used.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Update `JobResultViewer` to display a 'Respond to Result' button at the top/appbar specifically when `_currentJob.type == JobType.generic`. When clicked, it must create/update a `Conversation` with the job's prompt and result, trigger a callback to set this conversation as `_activeConversation` in the main page, and then pop the viewer modal.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Refactor the `genericPrompt` method signature in `AiDataSource` (and all implementing classes) to include optional named parameters: `String? projectSnapshot` and `Conversation? conversationHistory`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - In `GeminiDataSource.genericPrompt`, translate the `conversationHistory` into a multi-turn `contents` array mapping to 'user' and 'model' roles. If a historical user message had `hadProjectSnapshot == true`, replace the snapshot text with a note: '[Project snapshot was provided here but removed for context length]'. Add the current `projectSnapshot` as a separate text part in the latest user message.
  - Update API clients (such as `GeminiDataSource` and `OpenAiDataSource`) to capture the raw server JSON response (using `jsonEncode(resp)`) and inject it into the respective Result object factories before returning.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - In `OpenAiDataSource.genericPrompt`, handle the `projectSnapshot` parameter securely by concatenating it directly to the end of the `prompt` string before passing it to the payload. Ignore the `conversationHistory` parameter.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
  - Update `SimpleTextResult` to include optional `conversationId` and `messageId` in its constructor. Modify its `filesToPersist` method to name the output file `answer_{conversation_id}_{message_id}.md` if these IDs are provided. Otherwise, fall back to `answer.md`.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
  - Modify the abstract `PersistableResult` class to include an optional `String? rawJson` field. Update the `filesToPersist()` method (or require subclasses to do so) to output `_raw.json` containing the `rawJson` string if it is not null.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/code_update_result.dart
  - Update all concrete implementations of `PersistableResult` (e.g., `CodeUpdateResult`, `CodePlanResult`, `CodeResult`, `SimpleTextResult`, `ImageRatingResult`, `ScreenshotReviewResult`, etc.) constructors and `fromJson` factories to accept and propagate the `rawJson` property.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_exceptions.dart
  - Modify `AiApiException` and its subclasses (`UnauthorizedException`, `RateLimitException`, `BadRequestException`, `UnexpectedResponseException`) to include an optional `String? rawResponse` parameter. Ensure HTTP clients pass `res.body` into these exceptions when throwing.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/failed_job_result.dart
  - Create a new `FailedJobResult` class extending `PersistableResult`. It must take an `errorMessage` and `rawJson`, and its `filesToPersist()` method should return `error.md` containing the error message, and `_raw.json` containing the raw response.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - In `AiCodeJobManager._run()`, catch `AiApiException`. If the caught exception contains a non-null `rawResponse`, instantiate a `FailedJobResult`, assign it to `job.result`, and explicitly set `job.status = JobStatus.error`.
- lib/modules/code_assistant_page/widgets/job_list.dart
  - Update `JobList` to allow the user to click on jobs that have `JobStatus.error` *only if* `job.result` is not null (e.g. `FailedJobResult`). This allows opening the `JobResultViewer` to inspect the `_raw.json` and `error.md` files for failed jobs.
