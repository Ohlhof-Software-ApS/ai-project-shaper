# Applied tasks report

- Applied tasks: 3
- Created files: 1
  - docs/agentic_qa_runbook.md

## Details by file
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Add a hard guard in plan auto-loop task application so plan-origin tasks targeting `test/` or root `integration_test/` are rejected/skipped with explicit logging/status notes, instead of being applied. Keep this guard scoped to implementation-plan flow (do not affect QA update flows that legitimately modify tests).
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Apply the same host-scope guard in manual task-application UX (`_onApplyAllTasks` / `_handleAddTask`) so user-triggered plan task application cannot write into host `test/` or root `integration_test/` paths from plan results.
- docs/agentic_qa_runbook.md
  - Add an in-repo runbook documenting the full agentic QA workflow for a local target project: prerequisites, runtime install step, exploratory run invocation, event/screenshot markers, artifact locations (`_ai_planning_meta_files/qa_agentic_*`, runtime report paths), auto-fix toggle behavior, and common troubleshooting. Ensure names match implemented flow (`Run Agentic QA`, `runAgenticQaFlow`, install/run/report/autofix phases).
