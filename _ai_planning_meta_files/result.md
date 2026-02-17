### QA Workflow Orchestrator Update

I have updated the `QaWorkflowOrchestrator` to strictly follow the new requirements.

#### 1. Device Configuration
- Introduced a specific constant `kTargetDeviceId` set to `4BD2E989-D9C7-4A9A-9121-0FCAC4221077` (from the provided iPhone 16 Plus string).
- Introduced `kTargetDeviceName` for display purposes.
- Updated the `flutter drive` command execution to include `-d $kTargetDeviceId`.

#### 2. Job-Based Execution
- **Driver Setup**: The `_ensureTestDriverExists` method now executes inside a `JobType.taskApply` job. This ensures the setup step is visible in the UI job list with a status indicator.
- **Test Execution**: The `_runTestsAndReviewScreenshots` method logic has been moved into a `JobType.generic` job titled "Run Integration Tests...".
  - The `flutter drive` process runs within this job's generator.
  - The job remains in the "Running" state while tests execute.
  - The resulting logs are persisted as a markdown file upon completion.
  - Screenshot review jobs spawned during execution are correctly linked to the main QA flow group.

#### 3. Flow Adjustments
- The orchestration now awaits these new jobs properly using `_waitForCompletion`, ensuring the sequence (Setup -> Execute -> Summarize) is maintained while providing full visibility in the UI.