// QA Runtime Local Runbook (concise)
// ==================================
//
// Scope
// -----
// Minimal setup and execution reference for the exploratory QA runtime,
// including required defines/config, installer invocation, artifact paths,
// and auto-fix handoff behavior.
//
// Setup checklist
// ---------------
// - Target is a Flutter project.
// - `integration_test` and `test_driver` are available.
// - AI provider key configured in AI Project Shaper.
// - Project selected in picker points to target root.
//
// Installer invocation
// --------------------
// Installer is run automatically inside the `Run Agentic QA` flow.
// Equivalent programmatic call:
//
//   final report = await QaRuntimeInstaller().installRuntime(
//     targetProjectRoot: '<target_root>',
//   );
//
// Required runtime dart-defines (manual runs)
// -------------------------------------------
// - `AI_SHAPER_QA_SESSION_ID` (recommended)
// - `AI_SHAPER_QA_SCENARIO`   (optional)
// - `AI_SHAPER_QA_GOAL`       (optional)
// - `AI_SHAPER_QA_MAX_STEPS`  (optional)
// - `AI_SHAPER_QA_MAX_DURATION_MINUTES` (optional)
// - `AI_SHAPER_QA_PLANNER_URL` (optional remote planner)
//
// Manual exploratory run command
// ------------------------------
//   flutter drive \
//     -d <DEVICE_ID> \
//     --driver=test_driver/ai_shaper_driver.dart \
//     --target=integration_test/ai_integration_test.dart \
//     --dart-define=AI_SHAPER_QA_SESSION_ID=<session>
//
// Artifact locations
// ------------------
// - Installer manifest: `.ai_shaper_qa_runtime.json`
// - Runtime reports: `integration_test/qa_runtime_reports/*.json`
// - Runtime screenshots: `screenshots/qa_runtime/<sessionId>/*.png`
// - Planner/meta outputs: `_ai_planning_meta_files/qa_runtime_install_*` and
//   `_ai_planning_meta_files/qa_agentic_*`
//
// Auto-fix handoff flow
// ---------------------
// 1) Enable `Agentic QA auto-fix` in UI.
// 2) Start `Run Agentic QA`.
// 3) If exploratory run fails and trigger says fix required, orchestrator enters
//    QA update loop automatically.
// 4) Updated artifacts are written to `_ai_planning_meta_files` folders.
