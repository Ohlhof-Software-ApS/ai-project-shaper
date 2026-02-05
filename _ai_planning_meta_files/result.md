### Answer to the plan request

I have formulated a plan to address the issues with the acceptance criteria editor connectivity, the visual review toggle, and the asset list in the review snapshot.

### Implementation Plan

1.  **Refine `ProjectSnapshotBuilder`**:
    *   Modify `buildAssetListSnapshot` to accept an optional custom `header` string. This allows specifying the context-specific message ("list of existing assets, to check if...") for the review phase while keeping the default for other phases.

2.  **Update `WorkflowOrchestrator`**:
    *   Update `runAutoPlanCycle` to accept a `bool Function()? isVisualReviewEnabled` callback. This allows the orchestrator to check the live state of the "visual review" toggle at runtime within the loop.
    *   Inside the orchestration loop, modify the Visual Review step to check this dynamic condition (`isVisualReviewEnabled?.call()`) in addition to the existence of the handler.
    *   **Crucial Fix**: Immediately before scheduling the Review job, re-fetch the acceptance criteria from the plan job result. This ensures that any edits made by the user during the earlier steps (Apply/Update) are captured and used for the review.
    *   Construct the review input by appending the asset list snapshot using the new specific header text.

3.  **Update `GlobalJobStarter`**:
    *   Pass the new `isVisualReviewEnabled` parameter through `runPlanWorkflowAuto` to the orchestrator.

4.  **Update `AiCodeAssistantPage`**:
    *   Modify `_PlanStatusBanner` to accept an `onEditStart` callback.
    *   In `_showCriteriaEditor`, invoke `onEditStart` before showing the dialog. This allows the parent to react (e.g., enable visual review).
    *   In `_AiCodeAssistantPageState`, implement `onEditStart` to set `_visualReviewEnabled = true`.
    *   Update the `runPlanWorkflowAuto` call to pass `_onVisualReviewRequest` unconditionally as the handler, and provide `() => _visualReviewEnabled` as the live check.