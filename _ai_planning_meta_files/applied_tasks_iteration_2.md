# Applied tasks report

- Applied tasks: 11
- Created files: 1
  - docs/qa_agentic_runbook.md

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Refactor both plan kickoff paths to preserve raw multiline user input (remove newline flattening) and pass it as detached plan-request content instead of coercing everything into a single-line `//PLAN ...` string.
  - Expose a first-class Agentic QA command flow in main UI (with optional auto-fix toggle) and surface phased status updates for install, run, report, and fix orchestration.
- lib/modules/code_assistant_page/utils/structured_input_normalizer.dart
  - Enhance structured normalization so plain-text plan requests from UI are always injected as a dedicated `## PLAN REQUEST` section while preserving formatting and coexisting with existing note sections, file-based `//PLAN` comments, and conversation history.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Finalize OpenAI plan instruction text by removing stale TODO drift and explicitly codifying detached plan-request authority plus strict `tasks[i] -> fileNameToAddTheTaskTo[i]` mapping semantics.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Mirror the finalized OpenAI plan contract language in Gemini plan instructions (including detached request handling and strict index mapping) and remove stale alignment TODOs.
- lib/modules/code_assistant_page/utils/qa_runtime_installer.dart
  - Extend `.ai_shaper_qa_runtime.json` manifest generation to include summary status counters and per-file outcome records (created/updated/skipped/failed) in addition to version/timestamp/hash data.
- lib/constants.dart
  - Introduce a non-test runtime template root constant (outside host `test/` and root `integration_test/`) for QA runtime source templates to satisfy host-scope constraints.
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Update the QA runtime template registry to use the new non-test template source root, keep it as the single source of truth, and update driver template behavior for run/session traceability-safe output paths.
- integration_test/helper/ai_semantic_dump.dart
  - Implement semantic dump template output with required deterministic field names (`id`, `type`, `text`, `enabled`, `tappable`, `textInput`, `bounds`) and maintain stable state hash utility.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Pass and propagate a run/session identifier through agentic runtime invocation (`dart-define` + log/report/screenshot metadata) so screenshot artifacts are unambiguous per run.
- docs/qa_agentic_runbook.md
  - Add an in-repo runbook documenting exact agentic QA install/run/report/fix commands and local target-project workflow steps, matching implemented flow names.
