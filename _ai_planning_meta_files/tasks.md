Add `qaUpdate` and `qaRun` to the `JobType` enum. Update `JobTypeX` extension to provide labels ('Run Update Tests', 'Run Tests') and icons (e.g., `Icons.update`, `Icons.play_arrow`) for these new types.

Add `Future<SimpleTextResult> summarizeQaUpdate(String updateLog, {String? desiredFileName})` to the `AiDataSource` abstract class. Update `summarizeQa` signature to also accept optional `desiredFileName`.

Create `SummarizeQaUpdateRequestPayload` class extending `OpenAiRequestPayload`. It should instruct the AI to summarize the test update iterations (files changed, tasks applied) into a markdown report. The `properties` should match `SimpleTextResult`. Also update `SummarizeQaRequestPayload` to include instructions about using the specific `desiredFileName` if provided.

Implement `summarizeQaUpdate` in `OpenAiDataSource` using the new payload. Update `summarizeQa` implementation to pass the `desiredFileName` into the prompt construction logic so the AI uses it for the `fileName` JSON property.

Add `summarizeQaUpdate` static method to `GeminiPayloads`. It should return instructions and properties for summarizing the update loop. Update `summarizeQa` payload builder to accept `desiredFileName` and inject it into the instructions ('The output file must be named {desiredFileName}').

Implement `summarizeQaUpdate` in `GeminiDataSource` calling the payload builder. Update `summarizeQa` implementation to pass `desiredFileName`.

Implement `summarizeQaUpdate` in `BlackForestDatasourceImpl` (throw UnimplementedError).

Refactor `QaWorkflowOrchestrator`: 
1. Remove `runQaFlow`.
2. Add `Future<void> runUpdateLoop(GenerationJob parentJob)`. Logic: Init Git branch `ai/qa-update-{timestamp}`, run the iterative Review/Apply/Implement loop, maintain a log of changes, call `aiDataSource.summarizeQaUpdate` with a filename `qa_update_summary_{reverseTimestamp}.md`, commit, and merge.
3. Add `Future<void> runExecutionLoop(GenerationJob parentJob)`. Logic: Init Git branch `ai/qa-run-{timestamp}`, ensure driver, run tests & review screenshots, call `aiDataSource.summarizeQa` with filename `qa_execution_summary_{reverseTimestamp}.md`, commit, and merge.
4. Helper method to calculate reverse timestamp (string reversed).

Update `AiCodeAssistantPage`:
1. Remove the old 'QA Loop' button.
2. Add two new buttons in the UI: 'Run Update Tests' (calling `_startJob` with `JobType.qaUpdate`) and 'Run Tests' (calling `_startJob` with `JobType.qaRun`).
3. Update `_startJob` to handle these new types by creating a dummy initial job and then delegating to `QaWorkflowOrchestrator.runUpdateLoop` or `runExecutionLoop` respectively.