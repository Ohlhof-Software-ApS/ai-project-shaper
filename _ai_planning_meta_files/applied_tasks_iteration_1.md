# Applied tasks report

- Applied tasks: 5
- Created files: 1
  - lib/modules/code_assistant_page/widgets/visual_review_dialog.dart

## Details by file
- lib/modules/code_assistant_page/widgets/visual_review_dialog.dart
  - Create `VisualReviewDialog` widget in `lib/modules/code_assistant_page/widgets/visual_review_dialog.dart`. It should be a Dialog that is not dismissible (PopScope/barrierDismissible=false). It should display a title, a list of added screenshots with description fields, an 'Add Screenshot' button (using `EditorFilePickerButton` logic or similar), a 'Skip' button (returns empty list), and a 'Continue' button (returns list of `ContextImage`). The dialog should occupy roughly 80% of the screen width/height.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Update `AiCodeAssistantPage` in `lib/modules/code_assistant_page/code_assistant_page.dart`: 1. Add `bool _visualReview = true;` state variable. 2. Add a CheckboxListTile or Row with Checkbox for 'Visual review' below the 'always auto-run' checkbox. 3. Implement `Future<List<ContextImage>> _showVisualReviewDialog()` which calls `showDialog` with `VisualReviewDialog`. 4. In the `Plan implementation` section (EditorFilePickerButton onFilesPicked callback), update the call to `GlobalJobStarter.instance.runPlanWorkflowAuto`. Pass `_contextImages` (as a new list copy) and `onVisualReview: _visualReview ? _showVisualReviewDialog : null`.
- lib/modules/code_assistant_page/utils/global_job_starter.dart
  - Update `GlobalJobStarter` in `lib/modules/code_assistant_page/utils/global_job_starter.dart`: 1. Define `typedef VisualReviewCallback = Future<List<ContextImage>> Function();`. 2. Update `runPlanWorkflowAuto` to accept `List<ContextImage>? contextImages` and `VisualReviewCallback? onVisualReview`. 3. Pass these parameters to the `WorkflowOrchestrator` constructor or the `runAutoPlanCycle` method.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Update `WorkflowOrchestrator` in `lib/modules/code_assistant_page/utils/workflow_orchestrator.dart`: 1. Update `runAutoPlanCycle` signature to accept `List<ContextImage>? contextImages` and `VisualReviewCallback? onVisualReview`. 2. Pass `contextImages` to the generator for the `JobType.update` job. 3. Before creating the `JobType.review` job: - Initialize a list `reviewImages` with `contextImages`. - If `onVisualReview` is not null, await it. Add the returned images to `reviewImages`. - Pass `reviewImages` to the `reviewImplementation` generator call.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Update `GeminiDataSource` in `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart`: 1. Modify `_buildContextParts`. Remove the logic that caps the list at 5 images (`final limit = contextImages.length > 5 ? 5 : contextImages.length;`). Allow iterating over all provided `contextImages`. This fulfills the requirement that extra visual review images do not count towards the original limit (effectively allowing >5 images if strictly following the 'add after' logic).
