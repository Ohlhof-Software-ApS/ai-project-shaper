# Applied tasks report

- Applied tasks: 8
- Created files: 2
  - lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart
  - lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart

## Details by file
- lib/modules/code_assistant_page/utils/project_config.dart
  - Add `List<String> qaInstructions` to the `ProjectConfig` class and its `fromJson`/`toJson` methods. Update `ProjectConfigProvider` to expose this list via a getter.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/screenshot_review_result.dart
  - Create a new class `ScreenshotReviewResult` extending `PersistableResult`. Properties: `int score` (0-100), `bool passed`, `String summary` (markdown). Implement `payloadProperties` schema for JSON parsing.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Update `AiDataSource` abstract class with four new methods: `reviewTests(String input, String qaInstructions, {List<ContextImage>? contextImages})` returning `CodePlanResult`; `implementTests(String input, {List<ContextImage>? contextImages})` returning `CodeUpdateResult`; `reviewScreenshot(String base64Image, String contextArgs)` returning `ScreenshotReviewResult`; and `summarizeQa(String executionLog)` returning `SimpleTextResult`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Implement specific prompts in `GeminiPayloads`: 1. `reviewTests`: Instruct AI to review test coverage vs code and `qaInstructions`, encouraging visual checks. 2. `implementTests`: Focused on writing Flutter integration tests. 3. `reviewScreenshot`: Instruct AI to score image 0-100. Fail (<50) if visually poor or missing elements. Return strict JSON. 4. `summarizeQa`: Instructions to compile a markdown report from logs.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Implement the four new methods in `GeminiDataSource` using `GeminiPayloads`. Ensure `reviewScreenshot` handles the image payload correctly (similar to `rateImage` but with the specific QA schema).
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Create `QaWorkflowOrchestrator` class. 1. Implement `runQaFlow(GenerationJob job)`. 2. **Phase 1 (Improvement)**: Loop: `ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot` -> `reviewTests` -> `TaskApplicator` -> `implementTests`. 3. **Phase 2 (Setup)**: Write a temporary `test_driver/ai_shaper_driver.dart` that implements `integrationDriver` with a `onScreenshot` callback. This callback must write the image bytes to a `screenshots/qa_{ts}` folder and `print('AI_SHAPER_SCREENSHOT:{...json path+args...}')`. 4. **Phase 3 (Execution)**: Use `Process.start` to run `flutter drive --driver=test_driver/ai_shaper_driver.dart --target=integration_test/app_test.dart` (iterate all found tests). Listen to stdout. When `AI_SHAPER_SCREENSHOT` is seen, pause (non-blocking wait), read file, call `reviewScreenshot`, store result. 5. **Phase 4 (Report)**: Aggregate results and call `summarizeQa`.
- lib/modules/code_assistant_page/utils/job_models.dart
  - Add `qaFlow` to the `JobType` enum. Update `JobTypeX` extension to provide a label ('QA Flow') and icon (e.g., `Icons.fact_check`).
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Add a new action button 'Run Full QA' in `AiCodeAssistantPage` (near 'Plan implementation'). This button should start a job of type `JobType.qaFlow`. Use `GlobalJobStarter` or direct manager call to initiate the `QaWorkflowOrchestrator` logic.
