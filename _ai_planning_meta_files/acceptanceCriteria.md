The `AiCodeAssistantPage` displays a "View/Edit Acceptance Criteria" button when a Plan job exists.
-Clicking the AC button opens a dialog where the user can edit the criteria text.
-Saving the AC dialog updates the `CodePlanResult` in the job manager, and subsequent Orchestrator review steps use the updated criteria.
-During the auto-loop, if visual review is enabled, the flow pauses and a "Visual Review" job appears in the list with `JobStatus.waiting` and a distinct visual style.
-Tapping the "Visual Review" job opens the `VisualReviewDialog`.
-Completing the Visual Review dialog resumes the orchestration flow.
-The prompt sent to the AI for code updates includes a list of existing assets from the `assets/` folder.
-The asset list excludes the `assets/generated` folder but includes `assets/generated_in_flow`.
-The asset list is formatted correctly with the specified header.