# Applied tasks report

- Applied tasks: 9
- Created files: 0

## Details by file
- lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart
  - Introduce a backward-compatible `target` locator object contract (`strategy`, `value`, optional `x`/`y`) in runtime next-action payload parsing. Accept both old and new planner formats (nested action object and legacy fields), enforce strict per-action validation, and emit actionable parse diagnostics when invalid combinations are returned.
- lib/qa_runtime_templates/helper/ai_action_models.dart
  - Extend runtime action model parsing/validation to carry both legacy fields and new target locator semantics. Preserve old `target_id`/`fallback_strategy` behavior while normalizing into a deterministic internal representation that executor logic can consume without breaking older planner outputs.
- lib/qa_runtime_templates/helper/ai_prompt_builder.dart
  - Update planner prompt contract to explicitly document allowed target strategies (`semantic_id`, `by_key`, `by_type`, `by_text`, `by_tooltip`, `coordinates`), strategy preference order, and strict one-action JSON output requirements with clear examples for ambiguous start-screen targets.
- lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart
  - Align OpenAI runtime request schema with the new target locator object while keeping existing legacy fields available for compatibility. Ensure planner requests still include scenario/goal/action history/semantic context plus full project context and keep non-fragile, reliability-first request behavior.
- lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart
  - Align Gemini runtime planner schema and instruction behavior with OpenAI contract, including new target object support and legacy compatibility. Remove/relax fragile short timeout behavior so long-running valid planner calls are not prematurely aborted.
- lib/qa_runtime_templates/helper/ai_runtime_project_snapshot_builder.dart
  - Enhance runtime project snapshot builder support used by provider calls so full project code context is consistently attached each step in provider-compatible entry format (ensuring Gemini/OpenAI parity for planner context quality).
- lib/qa_runtime_templates/helper/ai_action_executor.dart
  - Refactor executor target resolution into a deterministic strategy chain for `tap`/`enter_text`: semantic bounds → key finder → runtimeType finder → text finder → tooltip finder → coordinates. Implement deterministic fallback attempts, return used strategy plus attempt/failure telemetry, and preserve robust behavior when primary targeting fails.
- lib/qa_runtime_templates/ai_integration_test.dart
  - Add post-action progress verification in runtime loop by comparing pre/post UI state (state hash and meaningful transition checks). Track repeated ineffective actions for the same resolved target, emit `state_unchanged_after_action`/`fallback_used` events, and escalate to failure path instead of silently looping ineffective taps. Also emit planner/action-resolution lifecycle events (`planner_request_start/done`, `action_resolution_attempt/success/failure`).
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Bump QA runtime template registry version and changelog notes to reflect the new action targeting contract, parser compatibility guarantees, executor fallback logic, and runtime progress-check/observability enhancements so installer manifests reflect the upgraded runtime.

