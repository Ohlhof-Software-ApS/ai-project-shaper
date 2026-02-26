Synchronize or remove the legacy runtime harness file so it no longer diverges from `lib/qa_runtime_templates/ai_integration_test.dart` (planner lifecycle events, action-resolution lifecycle events, fallback events, and repeated-unchanged-state escalation must match source-of-truth behavior).

Port the new target-locator contract into this legacy mirror (`target.strategy/value/x/y` + legacy `target_id` compatibility), including strict validation and parse diagnostics parity with template `ai_action_models.dart`.

Update planner prompt contract text to explicitly require single-action JSON and the allowed target strategy chain (`semantic_id -> by_key -> by_type -> by_text -> by_tooltip -> coordinates`) to match template prompt builder semantics.

Update OpenAI runtime request schema in the legacy mirror to include new `action.target` object fields while preserving legacy `target_id` compatibility, and keep per-file project context attachment format aligned with template implementation.

Remove aggressive short hard timeout behavior from the legacy Gemini runtime mirror and align schema/payload contract with template Gemini runtime (`action.target` fields + legacy compatibility) to keep reliability-first behavior for long planner calls.