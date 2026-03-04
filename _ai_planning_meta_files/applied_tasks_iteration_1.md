# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Add a finalize-only helper in this file that prepares a clean working tree before integration-branch checkout/merge. The helper must run in git repo context and enforce this behavior: (a) ensure we are on the orchestration working branch when possible (or otherwise fail safely with a clear log), (b) run `git status --porcelain`, (c) if no changes exist, return success, (d) if changes exist, run `git add -A` and then `git commit -m "chore: finalize orchestration pending changes"` (or similarly explicit fixed message), and treat a benign "nothing to commit" result as success. This helper is the explicit exception to scoped commit policy and must stage/commit all lingering files (including files outside core folder) only for finalize-merge preparation.
  - Integrate the new helper into `_finalizeWorkingBranchLifecycle` so it is executed immediately before the method attempts checkout of the integration branch and merge of the working branch. Apply it only for the finalize path where integration and working branches differ and working branch still exists. If the helper reports failure, abort finalize flow early and log a clear "finalize merge skipped" reason instead of continuing to checkout/merge. Keep all existing success/failure merge handling behavior (merge attempt, merge abort on failure, re-checkout working branch on failure, delete working branch on success, workflow-context branch updates) intact.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Keep normal auto-commit policy unchanged for non-finalize flows. In this file, ensure the existing `_hasChangesInsideCoreFolder(...)` gating for non-image job commits remains active as-is (no broadening to all files). Add a short code comment near the relevant commit-decision logic clarifying that broad `git add -A` commits are intentionally limited to the finalize-merge exception in `WorkflowOrchestrator`, while regular job commits stay scope-restricted.

