# Plan: Nested, multi‑step Plan → Implement → Review workflows

This addresses the //PLAN in job_result_viewer.dart by splitting it into four concrete pieces:

1) Represent job hierarchies and review jobs
- Add a Review job type and basic parent/group metadata on jobs. This allows us to visually group all sub‑jobs (task application, update, review) under the original CodePlanResult job.

2) Manual flow from a Plan result
- In the JobResultViewer, when a job result is a CodePlanResult:
  - Provide “Apply all tasks as TODOs” (adds //TODO lines automatically to the right files).
  - Provide “Run Update from TODOs” (builds a fresh project snapshot and starts a Continue code job).
  - Provide “Run Review” (builds a fresh project snapshot and calls AiDataSource.reviewImplementation with the original plan’s acceptance criteria).
  - These child jobs are created with parentId/groupId so they are visually grouped to the plan job.

3) Automatic flow (“Auto‑loop”) with safe kill conditions
- Create a WorkflowOrchestrator which:
  - Applies TODOs from a plan, runs an Update job, then a Review job (with the plan’s acceptance criteria), parses review tasks, applies them, and repeats until either:
    - Review returns 0 open tasks, or
    - The iteration limit is reached, or
    - The review tasks are identical to the previous iteration (no progress).
- Each sub‑job is started as a grouped child under the original plan job; job titles indicate the iteration and role (apply, update, review).

4) Visual grouping in the job list
- Display child jobs indented and labeled as belonging to a group (the parent plan job). This satisfies the “at least visually” grouping requirement.

Why this fits your codebase
- You already have CodePlanResult, ReviewImplementationRequestPayload and a strong Job system.
- JobResultViewer already has per‑task “Add TODO” building blocks; we extract that logic into a shared TaskApplicator for both manual and automatic flows.
- A ProjectSnapshotBuilder mirrors your EditorFilePicker behavior to feed the entire project back to AI when needed.
- GlobalJobStarter is extended so nested UIs can spin up sub‑jobs for update/review and kick off the auto‑loop.

Implementation notes and design choices
- Minimal, non‑breaking changes to existing APIs: GenerationJob gains optional parentId/groupId/iteration; JobType adds review and taskApply; JobList renders indentation if parentId != null.
- We add a lightweight SimpleTextResult so “Apply Tasks” can be represented as a normal job (with a persisted summary).
- Orchestrator waits for jobs to finish by listening to the AiCodeJobManager and resolves when a job reaches success/error.
- Project snapshots are filtered via DevPathFilter and annotate each file with the same “//beginning of new file. file name: …” headers you already use.

Mapping back to the original //PLAN comment
- “Turn the CodePlanResult into a series of jobs…” → Implemented by Manual actions and Auto‑loop in JobResultViewer + WorkflowOrchestrator.
- “…start by adding the todo comments to the files…” → TaskApplicator + a formal TaskApply job (SimpleTextResult persisted).
- “…feed the entire project back… update the code…” → ProjectSnapshotBuilder + Continue code job.
- “…then create … reviewJob … with acceptance criteria …” → Review JobType + AiDataSource.reviewImplementation.
- “…repeat until 0 open tasks…” → Orchestrator loop with iteration/kill conditions.
- “…grouped (at least visually) to that job.” → parentId/groupId on GenerationJob and JobList indentation.
- “…manually as well as automatically” → Added buttons for manual steps and an Auto‑loop button with max iterations.
