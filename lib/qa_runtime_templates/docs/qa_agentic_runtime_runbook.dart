// Agentic QA Runtime Runbook (phase-mapped)
// ==========================================
//
// Purpose
// -------
// End-to-end instructions for running agentic QA against another local target
// Flutter project, aligned with the exact implementation phases emitted by
// `runAgenticQaFlow`.
//
// Required setup
// --------------
// - Select target project in AI Project Shaper.
// - Ensure git is initialized and writable.
// - Ensure Flutter drive can run on target device.
// - Configure AI provider key(s).
//
// Exact UI flow and phase names
// -----------------------------
// Start action: `Run Agentic QA`
//
// Status phase sequence (as emitted):
// - `init`             -> Preparing branch/context
// - `branch_ready`     -> Working branch selected
// - `install_start`    -> Runtime template install begins
// - `install_done`     -> Runtime install completed
// - `run_start`        -> Exploratory runtime execution begins
// - `run_done`         -> Runtime execution completed
// - `report_start`     -> Report persistence starts
// - `report_done`      -> Report persistence completed
// - `autofix_start`    -> Auto-fix loop starts (optional)
// - `autofix_done`     -> Auto-fix loop completed (optional)
// - `merge_start`      -> Squash merge to integration branch
// - `done`             -> Flow complete
// - `error`            -> Any terminal failure path
//
// Artifact map
// ------------
// Runtime installer artifacts:
// - `_ai_planning_meta_files/qa_runtime_install_<runId>/report.md`
// - `_ai_planning_meta_files/qa_runtime_install_<runId>/report.json`
// - `<target_root>/.ai_shaper_qa_runtime.json`
//
// Runtime execution artifacts:
// - `<target_root>/screenshots/qa_runtime/<sessionId>/*.png`
// - `<target_root>/integration_test/qa_runtime_reports/qa_runtime_report_<sessionId>_<timestamp>.json`
//
// Agentic report artifacts:
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/report.md`
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/report.json`
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/raw_execution.log`
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/auto_fix_trigger_payload.json`
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/summary.md`
//
// Auto-fix toggle behavior
// ------------------------
// - OFF: run produces reports only; no automatic repair loop.
// - ON: if run verdict is failed and trigger payload indicates repair, the
//   QA update orchestration is automatically invoked.
//
// Troubleshooting checklist
// -------------------------
// - `install_start` -> `error`:
//   check template source folder and target write permissions.
// - `run_start` -> `error`:
//   verify connected device id and run flutter drive manually.
// - Reports missing:
//   inspect marker output in logs (`AI_SHAPER_RUNTIME_*`, `AI_SHAPER_SCREENSHOT:*`).
// - Auto-fix not running while expected:
//   confirm toggle is ON and report payload has `shouldTrigger: true`.
