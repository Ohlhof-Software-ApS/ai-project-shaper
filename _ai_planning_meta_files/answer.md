### A) Structured Plan

**Goal**: Integrate an autonomous Quality Assurance (QA) loop into the existing AI coding workflow to generate, execute, and analyze end-to-end integration tests with visual checks.

1.  **Extend AI Data Source Capabilities**:
    *   Define `generateIntegrationTests` method: Accepts project snapshot + acceptance criteria. Outputs `integration_test/app_test.dart` and necessary mocks (e.g., for camera/permissions).
    *   Define `analyzeTestRun` method: Accepts test logs (stdout) and a list of screenshots (captured during test). Outputs a structured report (Pass/Fail) and a list of "Fix Tasks" if failed.

2.  **New Job Types**:
    *   `JobType.testGeneration`: Creates the test files.
    *   `JobType.testExecution`: Runs `flutter test integration_test` (or `flutter drive`) via `Process.run`, captures output, and locates generated screenshot files.
    *   `JobType.testAnalysis`: Feeds the results from execution to the AI for visual and logical verification.

3.  **Test Runner Infrastructure**:
    *   Create `TestRunnerService`: Helper to execute the shell commands and manage file paths for screenshots (handling platform specifics where possible, e.g., desktop vs emulator).

4.  **Orchestrator Update (`WorkflowOrchestrator`)**:
    *   Introduce a **QA Loop** phase following the existing **Implementation Loop**.
    *   **Logic**: `Plan Implementation` -> `Code/Review Loop` (Success) -> `Check if QA Enabled` -> `Generate Tests` -> `Run Tests` -> `Analyze`.
    *   **Feedback Loop**: If Analysis == Fail, convert "Fix Tasks" into a standard `CodeUpdate` job -> Apply Fixes -> Re-run Tests -> Re-analyze.

5.  **UI Integration**:
    *   Add "Enable AI QA" checkbox in `AiCodeAssistantPage` alongside "Auto-run".

### B) Implementation Details & Challenges

**Integration Strategy**:
The core logic fits well into the `WorkflowOrchestrator`. You currently have a `runAutoPlanCycle`. You can append a `runQACycle` at the end. The `AiDataSource` needs new payloads (`GenerateTestsRequestPayload`, `AnalyzeTestRunRequestPayload`) that specifically instruct the LLM to write Flutter integration tests using the `integration_test` package and `flutter_test`. 

**Key Challenges**:
1.  **Camera/Sensor Mocking**: Real hardware interactions (camera, gallery) often block integration tests or fail on simulators. The AI prompt must explicitly instruct to **mock** these channels (e.g., using `image_picker_platform_interface` to supply a fake image path) rather than trying to click system UI dialogs, which Flutter integration tests cannot control.
2.  **Screenshot Retrieval**: `binding.takeScreenshot()` saves files to the device/emulator filesystem. Extracting them to the host machine (where your tool analyzes them) requires platform-specific knowledge (e.g., `adb pull` for Android, or known paths for macOS/Windows desktop builds). **Assumption**: To keep it simple initially, assume the project runs on a desktop target (macOS/Windows) where file paths are shared, or use a `flutter drive` script that pipes screenshot bytes to stdout/host file.
3.  **Context Window**: Sending 20+ full-screen screenshots + verbose logs + source code to the AI analyzer will consume massive tokens. **Strategy**: The `testExecution` job should likely compress images or only send the specific screenshots marked as "critical check" points in the prompt.

### C) Code Comment
