I have planned the updates for `qa_workflow_orchestrator.dart` and `workflow_orchestrator.dart` to implement squash merging for all flows and enforce stricter branching logic for QA workflows.

### Plan

1.  **WorkflowOrchestrator (Plan Implementation)**:
    *   Modify the auto-merge logic at the end of `runAutoPlanCycle`.
    *   Replace `git merge --no-ff` with `git merge --squash`.
    *   Add an explicit `git commit` step after the squash merge.
    *   Update branch deletion to use `-D` (force delete) since squash merges do not mark the source branch as merged in the git history graph.

2.  **QaWorkflowOrchestrator (QA Flows)**:
    *   **Branching (`_initializeGitBranch`)**: Update logic to prioritize `dev` as the base/integration branch. It will check if `dev` exists and use it; otherwise, it falls back to the current branch. This aligns with the requirement to "ensure they are currently on the dev branch".
    *   **Merging (`_mergeBack`)**: Replace `git merge --no-ff` with `git merge --squash` followed by `git commit`.
    *   **Cleanup**: Use `git branch -D` for deleting the temporary QA branch after the squash merge.

This ensures a clean history on `dev` (one commit per feature/QA session) and consistent behavior across all AI workflows.