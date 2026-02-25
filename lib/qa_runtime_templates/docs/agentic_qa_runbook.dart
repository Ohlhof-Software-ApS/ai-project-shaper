// Agentic QA Runbook (canonical)
// ==================================
//
// This document describes the end-to-end local workflow for running the
// implemented agentic QA flow against another Flutter target project.
//
// Flow names in code/UI
// ---------------------
// - UI action: `Run Agentic QA` (AiCodeAssistantPage)
// - Orchestrator entry: `QaWorkflowOrchestrator.runAgenticQaFlow(...)`
// - Runtime installer: `QaRuntimeInstaller.installRuntime(...)`
//
// High-level phases
// -----------------
// 1) init
// 2) branch_ready
// 3) install_start / install_done
// 4) run_start / run_done
// 5) report_start / report_done
// 6) autofix_start / autofix_done (only when auto-fix is enabled and needed)
// 7) merge_start
// 8) done (or error)
//
// Prerequisites
// -------------
// - Target project is a Flutter app and can run `flutter drive`.
// - Device/simulator used by the orchestrator is reachable.
//   (Current implementation uses a fixed device id/name in QaWorkflowOrchestrator.)
// - API key(s) for the configured AI provider are available.
// - Project root selected in AI Project Shaper points to the target Flutter project.
// - Git repository exists for the target project (flow creates/uses QA branches).
//
// Standard local workflow (UI)
// ----------------------------
// 1. Open AI Project Shaper.
// 2. Pick the target project root with the project picker.
// 3. (Optional) Provide scenario and goal in the prompt field:
//    - normal text body = scenario
//    - line starting with `goal:` = explicit goal
// 4. Toggle `Agentic QA auto-fix` as needed.
// 5. Press `Run Agentic QA`.
// 6. Monitor phase/status updates in the page.
//
// What runtime install does
// -------------------------
// Installer writes runtime templates into target project, including:
// - `integration_test/ai_integration_test.dart`
// - `integration_test/helper/*.dart` helpers
// - `test_driver/ai_shaper_driver.dart`
// - runtime manifest: `.ai_shaper_qa_runtime.json`
//
// Manual exploratory runtime invocation (after install)
// -----------------------------------------------------
// If you want to run the runtime manually inside the target project:
//
//   flutter drive \
//     -d <DEVICE_ID> \
//     --driver=test_driver/ai_shaper_driver.dart \
//     --target=integration_test/ai_integration_test.dart \
//     --dart-define=AI_SHAPER_QA_SESSION_ID=<session_id> \
//     --dart-define=AI_SHAPER_QA_SCENARIO="<scenario text>" \
//     --dart-define=AI_SHAPER_QA_GOAL="<goal text>"
//
// If the target project uses FVM:
//
//   fvm flutter drive ...
//
// Marker lines emitted during runtime
// -----------------------------------
// - Event marker: `AI_SHAPER_RUNTIME_EVENT:`
// - Screenshot marker: `AI_SHAPER_SCREENSHOT:`
// - Runtime report marker: `AI_SHAPER_RUNTIME_REPORT:`
//
// Artifact locations
// ------------------
// In target project:
// - `.ai_shaper_qa_runtime.json`
// - `screenshots/qa_runtime/<sessionId>/*.png`
// - `integration_test/qa_runtime_reports/qa_runtime_report_<sessionId>_<timestamp>.json`
//
// In planner/meta output folder (`_ai_planning_meta_files`):
// - `qa_runtime_install_<runId>/report.md`
// - `qa_runtime_install_<runId>/report.json`
// - `qa_agentic_<sessionId>/report.md`
// - `qa_agentic_<sessionId>/report.json`
// - `qa_agentic_<sessionId>/raw_execution.log`
// - `qa_agentic_<sessionId>/auto_fix_trigger_payload.json`
// - `qa_agentic_<sessionId>/summary.md`
// - optional `qa_agentic_<sessionId>/auto_fix_trigger.md`
//
// Auto-fix behavior
// -----------------
// Auto-fix runs only when BOTH are true:
// - UI toggle `Agentic QA auto-fix` is enabled
// - run report indicates failure and `autoFixTrigger.shouldTrigger == true`
//
// If triggered, orchestrator enters QA update loop (plan/review/apply/implement cycle)
// before final integration merge step.
//
// Troubleshooting
// ---------------
// - install_failed phase:
//   runtime template source folder is missing or install write failed.
// - run fails quickly:
//   verify device id/simulator availability and that flutter drive works manually.
// - no screenshots reviewed:
//   ensure driver marker lines are present and screenshot files are actually written.
// - repeated fallback behavior in runtime:
//   planner endpoint (`AI_SHAPER_QA_PLANNER_URL`) is empty/unreachable, so fallback
//   local action decisioning is used.
// - merge issues:
//   inspect git state; resolve conflicts or rerun from a clean branch state.
