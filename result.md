## Interpreting the `//PLAN` instructions

The core planning instruction is embedded in the OpenAI payload `CreateImplementationPlanRequestPayload`:

> You are given one or more project code files in a single string. In the project file you find comments starting with //PLAN which contain questions, statements where the user needs help planning an implementation of a desired feature or functionality. ...
>
> Your output structure consists of three parts...

This is not a TODO about the app’s behavior; it is the *spec* for how the AI should respond when the user runs a **Plan implementation** job. The good news is that the surrounding plumbing is already wired:

- `CreateImplementationPlanRequestPayload` defines the JSON schema for a plan.
- `CodePlanResult` implements the corresponding Dart model + persistence.
- `OpenAiDataSource.planImplementation` calls that payload and parses the result.
- `AiCodeAssistantPage` exposes a **Plan implementation** button that:
  - Collects files via `EditorFilePickerButton` → `EditorFilePickerModalPage`.
  - Builds a combined prompt via `CodeFileImportService.buildPromptFromPickedFiles`.
  - Starts a `JobType.plan` job using `OpenAiDataSource.planImplementation`.
- `JobList` and `JobResultViewer` handle display of generic `PersistableResult`s.
- `JobResultViewer` has special handling for `CodePlanResult` including:
  - Rendering `result.md` (plan markdown) and related files.
  - Exposing **Plan workflow** actions (apply tasks, run update, run review, auto-loop).
- `WorkflowOrchestrator` can run an automatic plan→apply→update→review loop based on a `CodePlanResult`.

So the `//PLAN` requirements are already implemented at an architectural level. What remains to get full value is mostly **verification and polish** rather than new core features.

Below I break the original spec into concrete aspects and derive implementation/verification tasks from it.

---

## 1. Ensure `//PLAN` markers are correctly detected and routed into prompts

Although the AI instructions talk about `//PLAN` comments, the app must ensure those comments survive into the text that is fed to `planImplementation`.

### Current behavior

- `EditorFilePickerModalPage` lets users pick files from the selected project root.
- `CodeFileImportService.buildPromptFromPickedFiles`:
  - Reads each selected file.
  - Removes comment lines that contain **file paths** using `FilePathCommentLineCleaner`.
  - Prepends a header line `//beginning of new file. file name: <path>`.
  - Concatenates files.
- Nothing here strips `//PLAN` comments.
- The project-wide snapshot builder `ProjectSnapshotBuilder.buildSnapshot` also does not remove `//PLAN` markers—only path-embed comments.

### Implications

- Existing `//PLAN` comments inside project files arrive intact in the model input.
- The `CreateImplementationPlanRequestPayload` can rely on those markers to drive its behavior.

### Gaps and tasks

1. **Verify `//PLAN` survives prompt construction**
   - Manually create a Dart file in a test project with a `//PLAN` comment.
   - Use **Plan implementation** on that file only.
   - Inspect the prompt that goes to OpenAI (e.g., by temporary logging in `OpenAiDataSource.planImplementation` or in the HTTP payload) and ensure the comment is present.

2. **Verify directory-level counts and cleanup respect PLAN markers**
   - `FileSystemDataSourceIo` uses `PlanDetector.isPlanLine` to count markers per file/dir.
   - `MarkerCommentCleaner` can remove PLAN markers via the ‘Clean comments’ popup.
   - Confirm that cleaning PLAN comments:
     - Decrements the `planCount` in the file browser.
     - No longer shows those lines in the plan prompts for newly run Plan jobs.

This mostly requires tests/sanity checks rather than code changes.

---

## 2. Verify the Plan job’s output matches the 3‑part schema

The spec requires:

1. `result` – markdown answer string explaining the plan and mapping from original `//PLAN` comments.
2. `tasks` – list of detailed implementation tasks.
3. `fileNames` – list of corresponding file names, index-aligned with `tasks`.
4. `acceptanceCriteria` – list of acceptance criteria strings.

### Current mapping

- `CreateImplementationPlanRequestPayload` builds a JSON schema matching `CodePlanResult.payloadProperties()`:
  - `result` (string, max 99999 chars)
  - `fileNames` (string array)
  - `tasks` (string array)
  - `acceptanceCriteria` (string array)
- `OpenAiRequestPayload` and the Responses API schema wiring enforce required fields via JSON-schema.
- `OpenAiDataSource.planImplementation`:
  - Calls `_post(CreateImplementationPlanRequestPayload)`.
  - Extracts the first `json` content part.
  - Parses to `CodePlanResult.fromJson`.
- `CodePlanResult` persists:
  - `result.md`
  - `fileNames.md`
  - `acceptanceCriteria.md`
  - `tasks.md`

### Gaps and possible refinements

1. **Enforce alignment between `tasks` and `fileNames` at use sites**
   - Currently, `WorkflowOrchestrator` trusts that `currentTasks` and `currentFiles` have matching length and index semantics.
   - If the model outputs fewer `fileNames` than `tasks`, some tasks will get `''` as target in `TaskApplicator.apply` (handled by creating `lib/new_file.dart`), but that might be surprising.
   - Consider:
     - Adding a small normalizer in `WorkflowOrchestrator.runAutoPlanCycle` to pad `fileNames` with `''` until it matches `tasks.length`.

2. **Human clarity in `result.md`**
   - The spec asks to mention how split questions/plan-parts correlate with original comments.
   - This is handled purely at the prompt level; code can’t enforce it, but you might:
     - Add light system-guidance, e.g. change the instructions to explicitly encourage headings per original PLAN marker (optional).

3. **Viewer integration**
   - `JobResultViewer` already:
     - Recognizes `CodePlanResult`.
     - Exposes `_planTasks`, `_planFileNames`, `_planAcceptanceCriteria` for the Plan workflow & Proposed tasks panel.
   - The mapping from `fileNames`+`tasks` to UI is correct.

This area is mostly fine; the only code-level improvement worth considering is explicit alignment padding where tasks > fileNames.

---

## 3. Plan workflow: from PLAN → TODOs → updates → reviews

The spec implies that the plan should lead to actionable steps; your code already implements a fairly sophisticated loop.

### Current high‑level flow

1. User selects files with `//PLAN` and runs **Plan implementation**.
2. OpenAI returns `CodePlanResult`.
3. User opens that job in `JobResultViewer`.
4. From there:
   - **Plan workflow** panel allows:
     - `Apply tasks` → converts tasks + fileNames into `//TODO` comments using `TaskApplicator.apply`.
     - `Run Update from TODOs` → builds a snapshot via `ProjectSnapshotBuilder` and calls `continueCode`.
     - `Run Review` → builds snapshot and calls `reviewImplementation` with stored `acceptanceCriteria`.
     - `Auto-loop` → uses `GlobalJobStarter.runPlanWorkflowAuto` → `WorkflowOrchestrator.runAutoPlanCycle` to iterate apply→update→review until:
       - Tasks empty, or
       - Review tasks repeat (no progress), or
       - `maxIterations` hit.
5. Review results are again `CodePlanResult`-shaped (but without acceptanceCriteria) and feed back into the task set for the next iteration.

### Implementation quality

This architecture aligns perfectly with the PLAN spec:

- The first PLAN job produces the structured plan.
- Derived tasks are applied as TODO markers.
- Subsequent LLM calls operate on the updated codebase and acceptance criteria.

### Gaps and small improvements

1. **Task/file length mismatches in `WorkflowOrchestrator`**
   - Same as above: if `fileNames.length < tasks.length`, some tasks will get default `lib/new_file.dart` in `TaskApplicator.apply`.
   - Consider padding or logging.

2. **Surface which tasks are already applied**
   - `TaskApplicator` returns a Markdown report, persisted via `SimpleTextResult`.
   - Users can inspect this via `JobResultViewer`, but it’s decoupled from the original plan view.
   - This is fine for now; deeper cross-linking is optional polish.

Overall, the PLAN lifecycle is sound and already implemented.

---

## 4. Leverage PLAN tasks in the editor UI (manual path)

Apart from the automatic loop, `JobResultViewer`’s **Proposed tasks** panel gives a manual workflow:

- For each plan task:
  - Shows `fileLabel` from `fileNames[index]`.
  - Allows:
    - Copying the task to clipboard.
    - Applying it as a `//TODO` directly to a resolved file via `_handleAddTask`.
- `_handleAddTask` uses `JobPathResolver` to resolve `fileLabel` smartly and offers dialogs when not found.

This is a manual complement to the PLAN automation and already satisfies the “help the user get started” part of the spec.

There are no obvious missing pieces here.

---

## 5. How this all maps back to the single `//PLAN` specification

The original `//PLAN`-spec comment has effectively been decomposed into these concrete behaviors, which are implemented as follows:

1. **“Review the input, understand it thoroughly”**
   - `CodeFileImportService` and `ProjectSnapshotBuilder` gather relevant code and structure.
   - OpenAI is given the full multi-file snapshot with markers.

2. **“Work through all the comments starting with //PLAN”**
   - Achieved via the `CreateImplementationPlanRequestPayload` instructions; no extra app code required.

3. **“Sometimes it makes sense to reformulate the plan comments into multiple questions, implementation steps or investigation tasks”**
   - Model behavior driven by the prompt; results are materialized into `CodePlanResult.tasks` and `CodePlanResult.result`.

4. **“Your output structure consists of three parts”**
   - Materialized in the JSON schema and `CodePlanResult` implementation.

5. **“The answer must be actionable and help the user get started”**
   - Directly supported by:
     - Task lists + file labels.
     - Manual task application in `JobResultViewer`.
     - Automated apply/update/review loop in `WorkflowOrchestrator`.

There is no missing core feature tied to the PLAN spec; remaining work is limited to validation and minor robustness improvements.

---

## Implementation task list (for an AI or human implementer)

Below each task is labeled with the target file.

1. **Add optional normalization for mismatched `tasks`/`fileNames` in the plan workflow**  
   File: `lib/modules/code_assistant_page/utils/workflow_orchestrator.dart`
   - Before calling `TaskApplicator.apply` in `runAutoPlanCycle`, insert logic:
     - If `currentFiles.length < currentTasks.length`, extend `currentFiles` by appending empty strings until lengths match.
     - Optionally log (or include in `applyPrompt`) a short note about missing file labels to make behavior visible.

2. **(Optional, similar guard in JobResultViewer manual PLAN tasks)**  
   File: `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`
   - When building `_planTasks` and `_planFileNames` in `_refreshFromJob`, verify that if `fileNames.length < tasks.length`:
     - Pad `fileNames` with `''` or `'Unspecified'` to the same length so the UI never indexes out of range.

3. **Manual sanity test hooks for PLAN input visibility (temporary logging)**  
   File: `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart`
   - Add (and later remove) a guarded debug print around `_post(CreateImplementationPlanRequestPayload)`:
     - E.g., log the first 500–1000 characters of `input` for a Plan call (behind a bool or assert) to visually confirm that `//PLAN` comments appear.
   - Ensure logs are concise and do not leak secrets; remove in production or gate by Dart assert.

4. **Add a short developer README note on the PLAN flow (non-code task)**  
   File: `lib/README.md` or a new `docs/plan_workflow.md` (not present yet)
   - Document:
     - How to use **Plan implementation** from the Code Assistant page.
     - How `//PLAN` markers in source drive the AI planner.
     - How to run the automatic plan workflow and interpret the generated plan files (`result.md`, `tasks.md`, etc.).
   - This is purely documentation but makes the feature discoverable.

5. **Unit tests for PLAN marker detection and cleanup**  
   Suggested new test files (if you maintain tests):
   - `test/editor_browser/plan_detector_test.dart`
     - Ensure `PlanDetector.isPlanLine` returns true for typical variants like:
       - `//PLAN add support for artwork pipeline presets`
       - `//  PLAN: investigate persistence`
       - `/// PLAN rewrite orchestrator`
   - `test/editor_browser/marker_comment_cleaner_plan_test.dart`
     - Create a temp directory with `.dart` and `.md` files containing PLAN, TODO, QUESTION lines.
     - Run `MarkerCommentCleaner.cleanProject` with `{MarkerKind.plan}` and verify:
       - PLAN lines removed.
       - Other markers untouched.
       - Summary counters match.

6. **High-level integration test of Plan → Apply → Update → Review loop**  
   This can be partly manual or implemented as an integration test harness.  
   Files touched: no production changes; create `test/plan_workflow_orchestrator_smoke_test.dart`.
   - Use a fake `AiDataSource` implementation that:
     - For `planImplementation`, returns a fixed `CodePlanResult` with 1–2 tasks and simple fileNames.
     - For `continueCode`, returns a no-op `CodeUpdateResult`.
     - For `reviewImplementation`, returns either:
       - A `CodePlanResult` with empty `tasks` to simulate “all criteria met”, or
       - Another `CodePlanResult` with modified tasks to test iteration.
   - Assert that `WorkflowOrchestrator.runAutoPlanCycle`:
     - Calls `TaskApplicator.apply` via the JobManager (can be verified via a spy/stub or the presence of `SimpleTextResult` jobs).
     - Stops when tasks are empty or when tasks repeat across iterations.

7. **(Optional) Minor UX copy clarifications for PLAN features**  
   Files: primarily `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`
   - In the **Plan workflow** panel, add a short explanatory subtitle text (e.g., under the title `Plan workflow`) explaining that this is driven by `//PLAN` markers and the created acceptance criteria.
   - Keep it concise, e.g. a `Text` widget with `bodySmall` style.

These tasks are intentionally small and focused; the existing architecture already meets the PLAN spec.

---

## Acceptance criteria

These criteria can be used by a human or an automated checker to confirm that the PLAN-related functionality behaves as intended.

1. **PLAN markers preserved into prompts**  
   - When a file containing a `//PLAN ...` comment is selected via the **Plan implementation** button, the HTTP request payload sent by `OpenAiDataSource.planImplementation` contains that comment text in its `input` field (barring only stripping of path-embedding comments).

2. **Plan job produces complete, structured outputs**  
   - Running a Plan job against a small test project produces output persisted under the project root with the following files at least:
     - `result.md` containing a human-readable markdown plan.
     - `tasks.md` with a newline-separated list of tasks.
     - `fileNames.md` listing file names (one per line) corresponding in order to the tasks.
     - `acceptanceCriteria.md` listing acceptance criteria items.
   - The JSON unmarshalled into `CodePlanResult` exposes non-empty `result` and, for a non-trivial input, non-empty `tasks` and `acceptanceCriteria`.

3. **Task/file alignment does not crash workflows**  
   - If the underlying model returns more `tasks` than `fileNames`, both the automatic orchestrator and the manual plan workflow still run without throwing, and every task is applied either to its explicit fileName or to a sensible default (`lib/new_file.dart` or similar) rather than causing an index error.

4. **Manual PLAN workflow operations are usable from JobResultViewer**  
   - Opening a Plan job in `JobResultViewer` shows a **Plan workflow** section with enabled controls when `CodePlanResult.tasks` is non-empty.
   - Clicking **Apply tasks** starts a `JobType.taskApply` job and, after completion, a new file (e.g., `applied_tasks_plan.md`) exists in the project recording which tasks were added to which files.
   - Clicking **Run Update from TODOs** creates a `JobType.update` job that completes successfully and writes code updates to disk.
   - Clicking **Run Review** creates a `JobType.review` job that completes successfully and writes a review report + new plan tasks to disk.

5. **Automatic plan loop terminates correctly**  
   - When invoking **Auto-loop** from `JobResultViewer` for a Plan job and using a fake or controlled AI that:
     - Returns an empty task list on the first review → `runPlanWorkflowAuto` runs exactly one iteration and stops.
     - Returns the same task list for two consecutive iterations → `runPlanWorkflowAuto` stops without entering an infinite loop.
   - The UI’s auto-loop status text (`_autoLoopStatus`) is updated to indicate completion or failure, and `_autoLoopRunning` is set back to `false` at the end.

6. **PLAN comment counts and cleanup behave as expected**  
   - In the file picker tree (`EditorFilePickerModalPage`), directories and files containing lines like `//PLAN some idea` show a non-zero `planCount` badge.
   - Using the **Clean comments** popup and choosing **Remove PLAN comments** causes:
     - Those PLAN lines to be removed from the source files on disk.
     - Subsequent openings of the file picker to show updated `planCount` values reflecting removal.

7. **Manual task application from Plan/Evaluation results works end-to-end**  
   - In `JobResultViewer`’s **Proposed tasks** panel:
     - Clicking the copy icon next to a task copies a sanitized `//TODO`-ready text to the clipboard.
     - Clicking **Add TODO to file** for a task whose `fileLabel` resolves to an existing file path adds a `//TODO ...` line to that file.
     - If the `fileLabel` does not resolve, the user is prompted to either create a new file or pick an existing one; after selection, the TODO is appended to the chosen file and the task row displays a check mark.

If all these criteria hold, the system’s PLAN handling—from `//PLAN` markers in code, through AI planning and acceptance criteria, to both automatic and manual task application—can be considered correctly implemented and aligned with the original specification.
