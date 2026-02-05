I have planned the implementation of the enhanced workflow orchestration and UI updates. Here is the breakdown:

1.  **Asset List in Context**: I will modify `ProjectSnapshotBuilder` to include a function `buildAssetListSnapshot` that scans the `assets/` folder. It will list all files recursively but exclude the `assets/generated` folder (while keeping `assets/generated_in_flow`). This list will be appended to the project snapshot string in `WorkflowOrchestrator` before sending it to the AI for code updates.

2.  **Manual/Visual Review Job**: Instead of blocking the orchestrator with an immediate dialog, I will introduce a new `JobStatus.waiting` and `JobType.visualReview`. The orchestrator will create such a job and pause execution using a `Completer`. I will update `GlobalJobStarter` to manage a registry of pending UI actions (callbacks) keyed by Job ID. The `JobTile` widget will be updated to display a distinct "Action Required" state for `waiting` jobs and, when tapped, trigger the registered UI action (opening the `VisualReviewDialog`).

3.  **Acceptance Criteria (AC) Management**: I will add a persistent "View/Edit Acceptance Criteria" button to the `AiCodeAssistantPage` (above the job list). This button will be visible when there is an active Plan job. Tapping it will open a dialog to view and edit the criteria. I will add a method to `AiCodeJobManager` to allow in-place updates of a job's result so that the orchestrator picks up the edited criteria for subsequent iterations.

4.  **Orchestrator Logic**: The `WorkflowOrchestrator` will be updated to:
    *   Fetch the *current* acceptance criteria from the plan job at the start of each iteration (supporting live edits).
    *   Include the asset list in the prompt.
    *   Create the `visualReview` job and await user interaction via the `GlobalJobStarter` registry instead of calling a callback directly.

This covers all requested features: AC visibility/editing, non-blocking visual review job flow, and asset awareness.