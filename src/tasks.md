Extend job metadata and types
- Add fields to GenerationJob: String? parentId; String? groupId; int? iteration.
- Add new JobType.review and JobType.taskApply.
- Update JobTypeX label/icon for new types.
- Keep existing constructors backward‑compatible (new params optional).


Plumb metadata through job manager
- Change AiCodeJobManager.startJob signature to accept parentId, groupId, iteration (optional) and pass to GenerationJob.
- Ensure rerunJob preserves these fields.
- No behavioral changes to queueing; just metadata propagation.


Render grouped jobs in the list
- If job.parentId != null, indent tile, prefix title with a small arrow (↳) and show a subtle chip like “group: <short-parent-id> • iter N • <role>”.
- Keep overall order as is; grouping is visual (non‑blocking requirement).


Create TaskApplicator utility
- Extract logic from JobResultViewer to find/create files and append sanitized //TODO lines.
- API: TaskApplicator.apply({required List<String> tasks, required List<String> fileNames, required String rootPath}) returns a report (applied count, created files, failures) for persistence/logging.
- Include helpers: locateFilePathSmart, appendTodoToFile, sanitizeTask (reusing your existing patterns and DevPathFilter rules).


Create ProjectSnapshotBuilder utility
- Recursively traverse currentGlobalEditorRootPath, skip Dev/metadata via DevPathFilter.
- Include files with allowed extensions (e.g., .dart, .md, .yaml/.yml, .json; skip binaries).
- For each file: read, clean path comments via FilePathCommentLineCleaner, and append header + content.
- Return the merged string used as prompt for update/review jobs.


Add SimpleTextResult (PersistableResult)
- Persist a small report (e.g., applied_tasks.md) summarizing which tasks were added to which files.
- Used by the TaskApply job so applying TODOs is tracked like a regular job.


Implement WorkflowOrchestrator
- Methods:
  - Future<void> runAutoPlanCycle({required GenerationJob planJob, int maxIterations = 3});
  - Internals: _waitForCompletion(GenerationJob), _startTaskApplyJob(...), _startUpdateJob(...), _startReviewJob(...).
- Loop: apply tasks (from plan or last review), update, review; stop when review tasks.isEmpty, or iteration cap, or unchanged task set.
- Create sub‑jobs with parentId=planJob.id and groupId=planJob.id; set iteration; suffix titles with role.


Extend GlobalJobStarter
- Add startSubJob(...) to start any job with generator, titleSuffix, parentId, groupId, iteration.
- Add runPlanWorkflowAuto(GenerationJob planJob, {int maxIterations}) that instantiates WorkflowOrchestrator and calls runAutoPlanCycle.


Enhance JobResultViewer (manual & auto)
- When _currentJob.result is CodePlanResult:
  - Show a new “Plan workflow” panel with buttons:
    • Apply all tasks as TODOs (starts TaskApply job)
    • Run Update from TODOs (Continue code job)
    • Run Review (uses acceptance criteria from the plan)
    • Auto‑loop (with an input for max iterations; calls GlobalJobStarter.runPlanWorkflowAuto)
- Use ProjectSnapshotBuilder for inputs and GlobalJobStarter.startSubJob to start sub‑jobs with grouping metadata.
- Reuse TaskApplicator for the “apply all” operation.


Optionally expose small helpers on OpenAiDataSource
- No API changes required. Keep using existing continueCode(...) and reviewImplementation(...).
- Ensure reviewImplementation is wired (already implemented in OpenAiDataSource).


No interface change for AiDataSource
- Job orchestration calls existing AiDataSource methods; do not modify the interface.
- This keeps BlackForest datasource unaffected.


Note for imports and reuse of DevPathFilter
- Ensure TaskApplicator and ProjectSnapshotBuilder import DevPathFilter, FilePathCommentLineCleaner, and PersistantFileHelper as needed.
- Place them under modules/code_assistant_page/utils/.


Polish JobList grouping visuals (optional pass)
- Subtly color child rows or add a thin left border for child jobs to reinforce grouping.
- Keep performance intact; use simple conditionals in _JobTile.


Polish JobResultViewer UX (optional pass)
- Disable buttons while auto‑loop is running.
- Surface iteration progress and stop reason in a small status text area.
