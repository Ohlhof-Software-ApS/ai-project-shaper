# Applied tasks report

- Applied tasks: 8
- Created files: 1
  - docs/qa_agentic_runtime_runbook.md

## Details by file
- lib/modules/code_assistant_page/utils/structured_payload_context_builder.dart
  - Refactor context section assembly so detached `## PLAN REQUEST` blocks are emitted as dedicated `contextSections` entries (not only embedded inside `## PROJECT SNAPSHOT NOTE`), while preserving multiline text and coexistence with project file entries and conversation history.
- lib/qa_runtime_templates/helper/ai_action_models.dart
  - Add strict per-action payload validation in `AiActionDecision.fromPlannerResponse` / `AiAction.fromJson` (e.g., `tap` requires `target_id`, `enter_text` requires target or explicit fallback strategy, invalid combos become parser-level safe fallback) and propagate parse diagnostics in output JSON for robust logging.
- lib/qa_runtime_templates/helper/ai_action_executor.dart
  - Replace long/fragile settle behavior in scroll execution with bounded pumping/retry logic (no implicit long `pumpAndSettle` behavior); ensure each action path has deterministic max wait/exit behavior.
- lib/qa_runtime_templates/helper/ai_waits.dart
  - Broaden transient blocker detection to include common loader/overlay cases (e.g., progress indicators/route overlays) while keeping hard upper timeout bounds to avoid deadlock-like stalls.
- lib/modules/code_assistant_page/utils/qa_runtime_installer.dart
  - Remove legacy fallback to host root `integration_test` as runtime template source; if preferred template source folder is missing, fail explicitly with actionable error so source-of-truth remains unambiguous.
- lib/constants.dart
  - Update QA runtime template source constants/comments to eliminate legacy guidance that points to host root `integration_test` as template source, aligning code-level messaging with non-host-test scope intent.
- docs/qa_agentic_runtime_runbook.md
  - Add a runbook documenting end-to-end agentic QA execution for another local target project: prerequisites, runtime install phase, exploratory run phase, report artifact locations (`report.md`/`report.json`), auto-fix toggle behavior, and expected UI flow names/status phases.
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Bump QA runtime `runtimeVersion` after template/runtime behavior adjustments so manifest/report auditing correctly reflects runtime semantics changes.
