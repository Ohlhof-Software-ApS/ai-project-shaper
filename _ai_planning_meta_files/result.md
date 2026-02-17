# QA Workflow Split Plan

I have planned the separation of the QA workflow into two distinct user-initiated flows: **Update Tests** (Improvement Loop) and **Run Tests** (Execution & Verification). Each flow will have its own Git branch handling, summary generation, and specialized output.

### 1. Job Models Update
- Introduced `JobType.qaUpdate` and `JobType.qaRun` to distinguish the processes in the UI and history.
- Updated icons and labels for the new job types.

### 2. AI Data Source & Payloads
- Added `summarizeQaUpdate` to the `AiDataSource` interface to handle the specific reporting needs of the test improvement loop.
- Implemented corresponding payloads for **OpenAI** (`SummarizeQaUpdateRequestPayload`) and **Gemini** (`GeminiPayloads.summarizeQaUpdate`).
- Updated `summarizeQa` (execution summary) to accept a specific filename hint to support the required "reverse timestamp" naming convention.

### 3. Workflow Orchestrator Refactoring
- Removed the monolithic `runQaFlow`.
- Created `runUpdateLoop`: Handles the iterative Review -> Apply -> Implement cycle on a `ai/qa-update-{timestamp}` branch. Generates a summary named `qa_update_summary_{reverse_ts}.md`.
- Created `runExecutionLoop`: Handles Test Driver setup, execution, screenshot verification on a `ai/qa-run-{timestamp}` branch. Generates a summary named `qa_execution_summary_{reverse_ts}.md`.

### 4. UI Integration
- Replaced the single "QA Loop" button in `AiCodeAssistantPage` with two distinct buttons:
  - **Run Update Tests** (starts `qaUpdate` job)
  - **Run Tests** (starts `qaRun` job)
- Wired these buttons to the new orchestrator methods.