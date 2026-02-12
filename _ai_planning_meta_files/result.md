### Implementation Plan: End-to-End QA Orchestration Flow

Based on your detailed plan, I have designed a comprehensive QA workflow that integrates automated code review, test generation, execution, and visual validation. 

#### 1. Configuration & Data Structures
- **Project Config**: Extend `ProjectConfig` to support persistent `qaInstructions`. This allows users to define project-specific quality standards that persist across sessions.
- **New Result Types**: Create `ScreenshotReviewResult` to encapsulate visual scores (0-100), pass/fail status, and markdown summaries.

#### 2. AI Data Source Extensions
New capabilities will be added to the `AiDataSource` interface and `GeminiDataSource` implementation:
- **`reviewTests`**: Analyzes existing tests against the code and QA instructions. Returns a `CodePlanResult` (tasks).
- **`implementTests`**: Generates or updates test code (specifically targeting `test/` and `integration_test/`). Returns `CodeUpdateResult`.
- **`reviewScreenshot`**: Multimodal analysis of screenshots captured during test execution. Returns `ScreenshotReviewResult`.
- **`summarizeQa`**: Aggregates all findings into a final markdown report.

#### 3. QA Workflow Orchestrator (`QaWorkflowOrchestrator`)
This is the core engine (similar to the existing `WorkflowOrchestrator`) that manages the lifecycle:
1.  **Test Improvement Loop**: 
    - Fetches code + existing tests.
    - Asks AI to review tests against `qaInstructions`.
    - Applies tasks (TODOs) -> AI implements updates -> Reviews again (up to max iterations).
    - *Crucial*: Instructions will explicitly encourage adding visual checks (screenshots) after state changes.
2.  **Driver Setup**: 
    - Automatically generates/checks a `test_driver/ai_shaper_driver.dart` file. This driver acts as the bridge, listening for `binding.takeScreenshot` calls from the app, saving them to `screenshots/qa_{timestamp}/`, and printing the specific `AI_SHAPER_SCREENSHOT:{...}` token to stdout.
3.  **Test Execution**: 
    - Uses `Process.start` to run `flutter drive` targeting the integration tests.
    - Listens to `stdout` for the screenshot token.
    - When a screenshot is detected: pauses (conceptually), reads the image file, sends it to the AI for `reviewScreenshot`, and records the result.
4.  **Reporting**: 
    - Compiles test logs (pass/fail) and visual review scores into `qa_report_{timestamp}.md`.

#### 4. UI Integration
- Add a **"Run Full QA Flow"** button to the `AiCodeAssistantPage`.
- This triggers the orchestrator as a background job sequence, providing progress updates (e.g., "Improving tests...", "Running visual checks...", "Generating report").

This approach ensures that tests are not only functional but also visually verified by AI, mimicking a human QA tester's workflow.