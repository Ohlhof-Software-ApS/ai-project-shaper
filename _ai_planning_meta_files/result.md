# Acceptance Criteria Review

## 1. When starting a Plan, a new branch named `dev` (or `dev_N`) is created pointing to the starting commit.
**Fully Met.**
In `AiCodeAssistantPage` (file: `code_assistant_page.dart`), specifically within the `EditorFilePickerButton`'s `onFilesPicked` callback, the code identifies the current branch and attempts to create a `dev` or `dev_N` branch using `git branch candidate`. This occurs before any checkout to the `ai/` branch, ensuring `dev_N` points to the starting commit (HEAD).

## 2. The AI work continues to happen on the `ai/...` specific feature branch.
**Fully Met.**
In `AiCodeAssistantPage`, immediately after creating the `dev` branch candidate, the code executes `git checkout -b ai/...`. It then registers this branch in `GitWorkflowContext`. The `AiCodeJobManager` enforces this branch is checked out before saving any files via `GitWorkflowContext.instance.ensureOnBranch`.

## 3. After the AI Plan/Update/Review cycle completes successfully, the system automatically checks out the `dev_N` branch.
**Fully Met.**
In `WorkflowOrchestrator` (`workflow_orchestrator.dart`), the `runAutoPlanCycle` method contains logic that executes after the iteration loop finishes. If `!cycleFailed`, it retrieves the `integrationBranch` (which corresponds to `dev_N`) and executes `git checkout integrationBranch`.

## 4. The `ai/...` feature branch is merged into the `dev_N` branch.
**Fully Met.**
Inside the same success block in `WorkflowOrchestrator`, after checking out the integration branch, the code executes `git merge workingBranch` (where `workingBranch` is the `ai/...` branch).

## 5. The `ai/...` feature branch is deleted after the merge.
**Fully Met.**
Immediately following a successful merge in `WorkflowOrchestrator`, the code executes `git branch -d workingBranch` to delete the feature branch.

## 6. The final Git Summary report shows the status of the repository on the `dev_N` branch.
**Fully Met.**
In `WorkflowOrchestrator`, the `JobType.gitSummary` job is scheduled at the very end of the method. By this time, if the cycle was successful, the merge has occurred, and `GitWorkflowContext` has been updated to point to `integrationBranch` (`dev_N`). The job manager ensures this branch is checked out, and `GitSummaryService` runs `git diff` and `git log` on the current HEAD (`dev_N`).

## 7. If the AI cycle is cancelled or fails before completion, the merge does not happen.
**Fully Met.**
The `runAutoPlanCycle` method tracks a `cycleFailed` boolean. If any job in the loop fails or returns null (indicating cancellation/failure), `cycleFailed` is set to true. The merge block is guarded by `if (!cycleFailed ...)`, ensuring the `ai/...` branch is preserved and remains checked out for inspection upon failure.