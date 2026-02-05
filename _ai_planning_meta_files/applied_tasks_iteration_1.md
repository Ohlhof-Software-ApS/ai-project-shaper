# Applied tasks report

- Applied tasks: 7
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/job_models.dart
  - Add `JobType.visualReview` to the `JobType` enum and `JobStatus.waiting` to the `JobStatus` enum. Update `JobTypeX` extension to provide a label and icon for `visualReview` (e.g., Icons.visibility or similar).
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Add a method `updateJobResult(String jobId, PersistableResult newResult)` to `AiCodeJobManager`. This method should find the job by ID and replace its `result` property with the new value, then notify listeners.
- lib/modules/code_assistant_page/utils/global_job_starter.dart
  - Update `GlobalJobStarter` to include a mechanism for registering and executing pending UI actions. Add a `Map<String, Function(BuildContext)> _pendingUiActions`. Add methods `registerPendingUI(String jobId, Function(BuildContext) action)` and `executePendingUI(String jobId, BuildContext context)`. The execute method should look up the action, call it if found, and optionally remove it (or let the caller remove it).
- lib/modules/code_assistant_page/utils/project_snapshot_builder.dart
  - Add a static method `buildAssetListSnapshot({required String rootPath})` to `ProjectSnapshotBuilder`. This method should scan the `{rootPath}/assets` directory recursively. It must exclude any folder named `generated` but explicitly include `generated_in_flow` (or any other folder). It should return a string formatted as: "LIST OF ALREADY EXISTING ASSETS. These do not need to be re-generated, UNLESS they explicitly are tasked to be re-done:\n - {relative_path}\n...". If `assets` does not exist, return an empty string.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Refactor `WorkflowOrchestrator.runAutoPlanCycle`: 1) Inside the loop, before the Update step, call `ProjectSnapshotBuilder.buildAssetListSnapshot` and append the result to the snapshot prompt. 2) Before the Review step (or where visual review was checked), instead of calling `onVisualReview` directly, create a job with `type: JobType.visualReview` and `status: JobStatus.waiting`. Use `GlobalJobStarter.registerPendingUI` to register a callback that opens `VisualReviewDialog`. Create a `Completer`, await its future in the orchestrator. In the UI callback, when the dialog closes, complete the completer with the result (images) and set the job status to `JobStatus.success`. 3) At the start of the loop, retrieve the `CodePlanResult` from the plan job again to ensure any user edits to Acceptance Criteria are used.
- lib/modules/code_assistant_page/widgets/job_tile.dart
  - Update `JobTile` to handle `JobStatus.waiting`. Change the leading icon to something indicating user action (e.g., `Icons.pending_actions` or `hourglass`). If the status is `waiting`, the tile should have a distinct background color (e.g., amber tint). The `onTap` handler for the tile should check if status is waiting and, if so, call `GlobalJobStarter.instance.executePendingUI(job.id, context)`.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In `AiCodeAssistantPage`, insert a new widget above the `JobList`. This widget should listen to `_jobManager`. It should find the most relevant Plan job (e.g., the most recent one, or one belonging to an active group). If found, display a banner/button: "Current Plan: {prompt_preview} - View/Edit Acceptance Criteria". On tap, open a dialog showing the current criteria in a text field. On save, parse the text back into a list and use `_jobManager.updateJobResult` to update the plan job. Also, ensure the `GlobalJobStarter` is attached/detached correctly in init/dispose.
