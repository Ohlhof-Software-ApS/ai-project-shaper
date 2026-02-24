# Applied tasks report

- Applied tasks: 6
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Update the generic assistant job result file name to live under the conversation folder, e.g. use `'$kPlanningMetaDir/conversation_$conversationId/answer_${conversationId}_$answerId.md'` when constructing the `SimpleTextResult` in `_handleAskGeneric` so the persisted answer file is stored under `_ai_planning_meta_files/conversation_{id}/` while still retaining the unique conversation+answer id naming.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - In `JobResultViewer`, show an explicit unavailable banner or notice when the current provider is OpenAI and a generic assistant result is displayed (e.g., a `MaterialBanner` or inline warning) to satisfy the "Respond to result unavailable" requirement; also consider disabling the respond button when provider != Gemini to match the banner’s state.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - In `AiCodeJobManager._run`, after building a `FailedJobResult`, persist it to disk by calling `saveToDisk(basePath: job.basePathSnapshot)` (skip git operations) so failed jobs write `error.md` and `_raw.json` to the project output path even on error.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart
  - In `PersistableResult.saveToDisk`, bypass extension gating for `_raw.json` (and keep `.md` already allowed) so the raw API response is always written even when the project config restricts extensions.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - When `_extractFirstJson` returns null in OpenAI flows, throw `UnexpectedResponseException` with `rawResponse: jsonEncode(resp)` (and do the same for all OpenAI response-parse failures) so failed jobs have the full API response serialized into `_raw.json`. This includes `_executePayload` and other parsing paths such as `rateInput`, `createSummary`, `searchForInspiration`, and `genericPrompt`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - When `GeminiApiClient.extractFirstJson` returns null in Gemini flows, throw `UnexpectedResponseException` with `rawResponse: jsonEncode(resp)` (or a helper to centralize this) so failed jobs in Gemini also have `_raw.json` populated with the raw API response.
