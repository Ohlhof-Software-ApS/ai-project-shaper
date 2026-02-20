# Applied tasks report

- Applied tasks: 8
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Add 'Plan from Prompt' button in `AiCodeAssistantPage` below the 'Ask Generic Assistant' button. Implement the logic to sanitize input, build full project snapshot + asset list, prepend `//PLAN`, start a `JobType.plan` job, and trigger `runPlanWorkflowAuto` on success.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Add `Future<CodePlanResult> planQaUpdates(String input, String qaInstructions, {List<ContextImage>? contextImages})` and `Future<CodePlanResult> reviewTestImplementation(String input, String acceptanceCriteria, {List<ContextImage>? contextImages})` to `AiDataSource` abstract class.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Implement `GeminiPayloads.planQaUpdates`: Create a payload that instructs the AI to be a QA Lead, review current tests vs QA instructions, and output a plan with `acceptanceCriteria` and `tasks` (CodePlanResult). Do not use the generic plan payload.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Implement `GeminiPayloads.reviewTestImplementation`: Create a payload that instructs the AI to review test files against specific `acceptanceCriteria` and output `tasks` for missing/failing criteria (CodePlanResult).
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/qa_ai_requests_payloads.dart
  - Implement `planQaUpdates` and `reviewTestImplementation` in `GeminiDataSource` using the new payloads.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Create `PlanQaUpdatesRequestPayload` and `ReviewTestImplementationRequestPayload` in `qa_ai_requests_payloads.dart` for OpenAI, mirroring the Gemini instruction logic.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Implement `planQaUpdates` and `reviewTestImplementation` in `OpenAiDataSource` using the new request payloads.
- lib/main.dart
  - Refactor `QaWorkflowOrchestrator.runUpdateLoop` (and helper `_runImprovementLoop`) to: 1. Run a 'QA Plan' job first to generate Acceptance Criteria. 2. Enter a loop that Applies Tasks -> Implements Tests -> Reviews Implementation (using the AC from step 1) -> Loops if new tasks are found.
