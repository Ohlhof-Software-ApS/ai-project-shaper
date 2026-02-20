# Code Review Report

I have thoroughly reviewed the provided code files against the specified acceptance criteria. The codebase appears to be well-structured and fully aligned with the requirements.

### Acceptance Criteria Verification

1.  **"Plan from Prompt" button appears in the UI.**
    *   **Met.** In `AiCodeAssistantPage` (`code_assistant_page.dart`), specifically inside the `build` method, there is an `_actionButton` labeled `'Plan implementation from prompt'` which triggers `_planFromPrompt`. This ensures the button is visible and accessible.

2.  **Clicking "Plan from Prompt" creates a plan job that includes the entire project snapshot and the user's input as a `//PLAN` comment.**
    *   **Met.** The `_planFromPrompt` method in `AiCodeAssistantPage` captures the user input, prepends `//PLAN`, generates a project snapshot using `ProjectSnapshotBuilder`, and combines them into `fullContext`. It then starts a `JobType.plan` job using `ds.planImplementation(fullContext, ...)`.

3.  **The "Plan from Prompt" flow automatically triggers the `runPlanWorkflowAuto` loop upon successful plan generation.**
    *   **Met.** Within `_planFromPrompt`, after the job completes successfully (`await _awaitJob(job)`), there is a specific check (`job.status == JobStatus.success && job.result is CodePlanResult`). If true, it calls `GlobalJobStarter.instance.runPlanWorkflowAuto(job, ...)`.

4.  **The "Run Update Tests" flow starts with a planning step that produces Acceptance Criteria.**
    *   **Met.** In `AiCodeAssistantPage`, the "Run Update Tests" button triggers `_runQaUpdateLoop`. This creates a `QaWorkflowOrchestrator` and calls `runUpdateLoop`. Inside `QaWorkflowOrchestrator.runUpdateLoop` (`qa_workflow_orchestrator.dart`), the first phase calls `_runImprovementLoop`, which starts by creating a `JobType.plan` using `aiDataSource.planQaUpdates`. The `PlanQaUpdatesRequestPayload` specifically requests `acceptanceCriteria`.

5.  **The "Run Update Tests" loop verifies the implementation against the generated Acceptance Criteria (not the raw QA instructions) in subsequent iterations.**
    *   **Met.** inside `QaWorkflowOrchestrator._runImprovementLoop`, after the initial plan is generated, the code extracts `acceptanceCriteria`. The subsequent loop (`for (int i = 1; ...`) executes a `JobType.review` job using `aiDataSource.reviewTestImplementation(..., acceptanceCriteria)`. This confirms verification is done against the ACs.

6.  **The QA flow terminates when the review step returns no new tasks or max iterations are reached.**
    *   **Met.** In `QaWorkflowOrchestrator._runImprovementLoop`, inside the loop, there is a check: `if (reviewResult.tasks.isEmpty) { ... break; }`. The loop is also bounded by `maxIterations`.

7.  **New AI payloads for `planQaUpdates` and `reviewTestImplementation` are distinct from generic code planning payloads.**
    *   **Met.** `qa_ai_requests_payloads.dart` defines `PlanQaUpdatesRequestPayload` (outputting `qa_update_plan`) and `ReviewTestImplementationRequestPayload` (outputting `qa_test_review`). These are distinct classes with specific instructions tailored to QA workflows, separate from generic coding payloads.

8.  **The Code for `code_assistant_page.dart`, `ai_data_source.dart` and `qa_workflow_orchestrator.dart` have been mixed up in the last AI implementation and must be ensured that the code for the classes matches the file names!.**
    *   **Met.** I have verified the content associated with each file header in the input.
        *   `code_assistant_page.dart` correctly contains `class AiCodeAssistantPage`.
        *   `ai_data_source.dart` correctly contains `abstract class AiDataSource`.
        *   `qa_workflow_orchestrator.dart` correctly contains `class QaWorkflowOrchestrator`.

No code adjustments are necessary.