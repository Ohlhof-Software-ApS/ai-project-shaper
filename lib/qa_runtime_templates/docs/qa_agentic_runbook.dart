// Agentic QA Runbook (command-first quick guide)
// ===============================================
//
// This file is a concise, command-oriented companion to `agentic_qa_runbook.dart`.
// It mirrors implemented flow names and phases.
//
// Implemented flow names
// ----------------------
// - UI button: `Run Agentic QA`
// - Method: `runAgenticQaFlow(...)`
// - Internal phases: init -> install -> run -> report -> (auto-fix) -> merge -> done
//
// 1) Install runtime templates
// ----------------------------
// Runtime install is invoked automatically by `Run Agentic QA`.
// Programmatic equivalent:
//
//   final installer = QaRuntimeInstaller();
//   final report = await installer.installRuntime(targetProjectRoot: '<target_root>');
//
// 2) Execute exploratory runtime
// ------------------------------
// Automatic path: use `Run Agentic QA` in UI.
// Manual equivalent command (in target project):
//
//   flutter drive \
//     -d <DEVICE_ID> \
//     --driver=test_driver/ai_shaper_driver.dart \
//     --target=integration_test/ai_integration_test.dart \
//     --dart-define=AI_SHAPER_QA_SESSION_ID=<session_id> \
//     --dart-define=AI_SHAPER_QA_SCENARIO="<scenario>" \
//     --dart-define=AI_SHAPER_QA_GOAL="<goal>"
//
// (Use `fvm flutter drive ...` when target project is fvm-managed.)
//
// 3) Read generated reports
// -------------------------
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/report.md`
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/report.json`
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/raw_execution.log`
// - `_ai_planning_meta_files/qa_agentic_<sessionId>/auto_fix_trigger_payload.json`
//
// Runtime-side report files:
// - `integration_test/qa_runtime_reports/qa_runtime_report_<sessionId>_<ts>.json`
// - `screenshots/qa_runtime/<sessionId>/*.png`
//
// 4) Auto-fix handoff
// -------------------
// Toggle `Agentic QA auto-fix` in UI before pressing `Run Agentic QA`.
// If the run fails and trigger payload says `shouldTrigger: true`, orchestrator starts
// QA update loop automatically and persists additional logs/artifacts.
//
// 5) Common quick checks
// ----------------------
// - Device reachable?
// - Flutter drive command works manually?
// - Runtime template manifest exists: `.ai_shaper_qa_runtime.json`
// - Marker lines visible in logs:
//   - `AI_SHAPER_RUNTIME_EVENT:`
//   - `AI_SHAPER_SCREENSHOT:`
//   - `AI_SHAPER_RUNTIME_REPORT:`
