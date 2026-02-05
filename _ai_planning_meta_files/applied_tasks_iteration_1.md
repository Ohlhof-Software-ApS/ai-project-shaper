# Applied tasks report

- Applied tasks: 5
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/project_snapshot_builder.dart
  - Modify `buildAssetListSnapshot` to accept an optional named parameter `String? header`. If provided, use it as the introductory text for the asset list; otherwise, fallback to the existing default text.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Update `runAutoPlanCycle` signature to accept `bool Function()? isVisualReviewEnabled`. In the loop, change the Visual Review condition to check `if (onVisualReview != null && (isVisualReviewEnabled?.call() ?? true))`. Before the `JobType.review` generation step: 1) Re-access `currentPlanJob.result` (casting to `CodePlanResult`) to get the freshest `acceptanceCriteria` string. 2) Call `ProjectSnapshotBuilder.buildAssetListSnapshot` with the header "List of existing assets, to check if a referenced image from the code is missing:". 3) Append this asset snapshot to `snapshotAfter` used in the review generator.
- lib/modules/code_assistant_page/utils/global_job_starter.dart
  - Update `runPlanWorkflowAuto` to accept `bool Function()? isVisualReviewEnabled` and pass it to the `WorkflowOrchestrator.runAutoPlanCycle` call.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In `_AiCodeAssistantPageState`: 1. Update the `runPlanWorkflowAuto` call inside the `plan` job success block. Pass `onVisualReview: _onVisualReviewRequest` (remove the ternary check here) and pass `isVisualReviewEnabled: () => _visualReviewEnabled`. 2. In `_buildBody` or wherever `_PlanStatusBanner` is constructed, pass a new callback `onEditStart: () => setState(() => _visualReviewEnabled = true)`.
  - Update `_PlanStatusBanner` class: 1. Add `final VoidCallback? onEditStart;` to the constructor. 2. In `_showCriteriaEditor`, call `widget.onEditStart?.call()` before showing the dialog.
