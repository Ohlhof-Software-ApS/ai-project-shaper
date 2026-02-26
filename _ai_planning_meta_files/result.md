## Acceptance Criteria Review

### 1) Legacy + new planner action payload parsing (`target_id` and `target` object)
**Verdict: ✅ Pass (template runtime), ⚠️ partial repository-wide due stale mirror files**

- **Template runtime (source of truth) is compliant**:
  - `lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart`
    - `RuntimePlannerAction` supports both new `target` object and legacy `target_id` (bridge logic in `_normalize`).
  - `lib/qa_runtime_templates/helper/ai_action_models.dart`
    - `AiActionTarget` + `AiAction.fromJson` support new target object and legacy fallback.
- **But** legacy runtime copies under `integration_test/helper/*` still use older `target_id`-only contracts.

---

### 2) Invalid payloads produce explicit parse diagnostics + deterministic safe fallback
**Verdict: ✅ Pass**

- `RuntimeNextActionPayload.safeFallback(...)` and `fromModelJson(...)` set:
  - `parse_error`
  - `parse_message`
  - `parse_diagnostics`
- Deterministic fallback action path exists (`_heuristicFallbackAction`) and is emitted as structured runtime events.
- References:
  - `lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart`
  - `lib/qa_runtime_templates/ai_integration_test.dart` (`planner_request_done`, `planner_fallback`, `fallback_used` events)

---

### 3) Instructions/schemas expose target strategies + enforce single-action structured JSON (OpenAI + Gemini)
**Verdict: ⚠️ Partial**

- **Compliant in template source**:
  - `lib/qa_runtime_templates/helper/ai_prompt_builder.dart`
  - `lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart`
  - `lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart`
  - Includes `target.strategy/value/x/y` and legacy `target_id` compatibility.
- **Not aligned in legacy mirror runtime files** (`integration_test/helper/*`), which still document/schema around `target_id`-only.

---

### 4) Planner requests include scenario/goal/step/history/semantic context + full per-file project context every loop
**Verdict: ✅ Pass**

- Runtime loop sends scenario, goal, step index, semantic nodes, action history:
  - `lib/qa_runtime_templates/ai_integration_test.dart`
- Provider payloads attach full project snapshot as per-file entries on each step:
  - `lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart`
  - `lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart`
  - `lib/qa_runtime_templates/helper/ai_runtime_project_snapshot_builder.dart`

---

### 5) Executor strategy chain order + deterministic fallback attempts + used strategy telemetry
**Verdict: ✅ Pass**

- Chain implemented exactly in order:
  - `semantic_id → by_key → by_type → by_text → by_tooltip → coordinates`
  - File: `lib/qa_runtime_templates/helper/ai_action_executor.dart` (`_resolveTarget`)
- Attempt-by-attempt telemetry recorded (`resolution_attempts`, `resolution_strategy`, `used_fallback`).

---

### 6) Start-screen progression reliability via finder-based fallback strategies
**Verdict: ✅ Pass (capability present)**

- Finder-based strategies (`by_type`, `by_key`, `by_text`, `by_tooltip`) are executable when semantic center-tap is ineffective.
- Combined with repeated-ineffective-action escalation, this avoids infinite ineffective tap behavior.
- References:
  - `lib/qa_runtime_templates/helper/ai_action_executor.dart`
  - `lib/qa_runtime_templates/ai_integration_test.dart`

---

### 7) Structured observability events for planner + action resolution lifecycles, including failures/fallbacks
**Verdict: ✅ Pass**

- Events include planner lifecycle and resolution lifecycle:
  - `planner_request_start/done`, `planner_fallback`, `fallback_used`
  - `action_resolution_attempt/success/failure`
  - `state_unchanged_after_action`, `finish_bug`, `finish_success`
- Existing markers preserved:
  - `AI_SHAPER_RUNTIME_EVENT:` and `AI_SHAPER_RUNTIME_REPORT:`
- File: `lib/qa_runtime_templates/ai_integration_test.dart`

---

### 8) Repeated unchanged post-action state detection and escalation (no silent ineffective loop)
**Verdict: ✅ Pass**

- Repeated unchanged state for same action-target key is tracked and escalated to failure after threshold.
- File: `lib/qa_runtime_templates/ai_integration_test.dart` (`ineffectiveActionCounts`, `state_unchanged_after_action`, forced `finish_bug`)

---

### 9) Reliability-first long AI calls (no aggressive short timeout gates)
**Verdict: ⚠️ Partial**

- Active template OpenAI runtime path does **not** impose aggressive short call timeout.
- However legacy mirror Gemini runtime has short hard timeouts (`15s` connect, `45s` response) that can prematurely abort long valid calls if those files are used.
- File: `integration_test/helper/ai_runtime_gemini_data_source.dart`

---

### 10) `qa_runtime_template_registry.dart` runtime version increment + accurate changelog
**Verdict: ✅ Pass**

- Runtime version incremented and documented with contract/runtime behavior updates:
  - `lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart`
  - `runtimeVersion = '1.6.0'` with relevant notes.

---

## Summary
Core implementation in `lib/qa_runtime_templates` is largely compliant and well-aligned with the new runtime contract. The main compliance risk is **drift between template source-of-truth and legacy runtime mirror files under `integration_test/helper`**. Those mirror files still contain older schema/prompt contracts and shorter Gemini timeouts.