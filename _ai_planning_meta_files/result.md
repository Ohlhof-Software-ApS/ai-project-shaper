## Review Summary
I reviewed the provided project context by tracing the full planning path from UI entry points to provider payload assembly, then through orchestration follow-up calls and human-review pause/resume behavior. I also cross-checked the included test coverage that specifically targets structured payload rollout and provider alignment.

### How I reviewed
- **Planning entry points:**
  - `lib/modules/code_assistant_page/code_assistant_page.dart`
    - `_planFromPrompt()`
    - file-picker "Plan implementation" flow (`EditorFilePickerButton` callback)
- **Structured context normalization/building:**
  - `lib/modules/code_assistant_page/utils/structured_input_normalizer.dart`
  - `lib/modules/code_assistant_page/utils/structured_payload_context_builder.dart`
  - `lib/modules/code_assistant_page/models/project_snapshot_context.dart`
  - `lib/modules/code_assistant_page/utils/project_snapshot_builder.dart`
- **Provider payload assembly:**
  - OpenAI: `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart`
  - Gemini: `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart`
- **Conversation-history scoping & call sites:**
  - `openai_data_source.dart`, `gemini_data_source.dart` (`_resolveStructuredContext` + `allowConversationHistory` usage)
  - `workflow_orchestrator.dart`
- **Instruction templates:**
  - OpenAI: `coding_ai_requests_payloads.dart`
  - Gemini: `gemini_payloads.dart`
- **Human-review UI + orchestration pause/resume:**
  - `visual_review_dialog.dart`
  - `code_assistant_page.dart`
  - `utils/workflow_orchestrator.dart`
  - `widgets/job_tile.dart`
  - `utils/global_job_starter.dart`
- **Relevant tests present in context:**
  - `payload_context_rollout_test.dart`
  - `plan_provider_contract_alignment_test.dart`
  - OpenAI/Gemini structured payload tests
  - Orchestrator conversation-scope tests

---

## Acceptance Criteria Evaluation

### 1) Planning payload includes discrete file entries + separate contextual sections, including `PLAN REQUEST` when prompt starts with `//PLAN`
**Status: ✅ Met**

- `StructuredInputNormalizer.normalize(...)` detaches `//PLAN` requests via `_tryDetachPlanRequest(...)` and injects a `## PLAN REQUEST` section into structured context notes.
- `StructuredPayloadContextBuilder.build(...)` outputs:
  - `projectFiles` (discrete file list)
  - `contextSections` (note/tests/assets/coreSnapshot fallback as separate entries)
- Both provider payload builders then attach:
  - file entries one-by-one (`projectFiles`)
  - contextual entries one-by-one (`contextSections`)

Relevant files:
- `structured_input_normalizer.dart`
- `structured_payload_context_builder.dart`
- `open_ai_request_payload.dart`
- `gemini_request_payload.dart`

---

### 2) OpenAI and Gemini payload assembly are logically equivalent for structured input, stable order, no null/empty noise
**Status: ✅ Met**

- Both providers consume the same normalized output from `StructuredPayloadContextBuilder`.
- **Stable ordering:**
  - `projectFiles` are sorted by file path in `_normalizeFiles(...)`.
  - section order is deterministic: note → tests → assets → core snapshot fallback.
- **Noise suppression:** empty/whitespace sections are trimmed and skipped in both payload builders.
- Tests included in context explicitly check cross-provider structured mapping expectations.

Relevant files:
- `structured_payload_context_builder.dart`
- `open_ai_request_payload.dart`
- `gemini_request_payload.dart`
- `test/.../payload_context_rollout_test.dart`

---

### 3) Conversation history included only in initial plan generation, excluded from follow-up auto-loop update/review/task-apply
**Status: ✅ Met**

- Plan calls pass history:
  - `code_assistant_page.dart` both plan flows call `planImplementation(..., conversationHistoryJson: ...)`.
- Follow-up loop does **not** pass history:
  - `WorkflowOrchestrator.runAutoPlanCycle(...)` calls `continueCode(...)` and `reviewImplementation(...)` without history.
- Data sources enforce scope with `allowConversationHistory`:
  - `planImplementation` uses `allowConversationHistory: true`
  - `continueCode`, `reviewImplementation`, `evaluateCode`, QA follow-ups use `false`

Relevant files:
- `code_assistant_page.dart`
- `workflow_orchestrator.dart`
- `openai_data_source.dart`
- `gemini_data_source.dart`

---

### 4) Safe fallback when structured snapshot unavailable (no runtime failure/malformed payload)
**Status: ✅ Met**

- `_planFromPrompt()` wraps snapshot build in try/catch and continues if unavailable.
- When missing, planning still proceeds with detached plan request + safe text input path.
- Provider payload builders gracefully handle null/empty structured parts.

Relevant files:
- `code_assistant_page.dart` (`_planFromPrompt`)
- `structured_input_normalizer.dart`
- `open_ai_request_payload.dart`
- `gemini_request_payload.dart`

---

### 5) Plan-from-prompt and file-picker plan flow use same structured attachment strategy + same history scoping
**Status: ✅ Met**

- Both flows call `ds.planImplementation(...)` with:
  - `ProjectSnapshotContext`
  - optional `conversationHistoryJson`
- Both rely on the same downstream normalization/build pipeline.

Relevant files:
- `code_assistant_page.dart` (`_planFromPrompt`, file-picker callback)
- `structured_input_normalizer.dart`
- `structured_payload_context_builder.dart`

---

### 6) Provider planning/review instruction templates enforce aligned `tasks` + `fileNameToAddTheTaskTo` indexing and consistent structured-context interpretation
**Status: ✅ Met**

- OpenAI plan/review instructions explicitly require strict index alignment and same/identical lengths.
- Gemini plan/review instructions include matching constraints.
- Cross-provider contract tests included.

Relevant files:
- `open_ai_impl/coding_ai_requests_payloads.dart`
- `gemini_data_source_impl/gemini_payloads.dart`
- `test/.../plan_provider_contract_alignment_test.dart`

---

### 7) User-facing “Visual Review” wording changed to “Human Review” in planning loop UI (controls/dialog/status/job labels)
**Status: ✅ Met**

- Dialog title/body now uses Human Review wording.
- Planning loop toggle label uses human-review wording.
- Job label for `JobType.visualReview` is `Human Review`.

Relevant files:
- `widgets/visual_review_dialog.dart`
- `code_assistant_page.dart`
- `utils/job_models.dart`

---

### 8) Human-review pause/resume still works in orchestration loop
**Status: ✅ Met**

- Orchestrator creates a waiting review job and blocks on a `Completer`.
- Pending UI action registration/execution resumes the job when user continues.
- `JobTile` waiting-state tap triggers continuation via `GlobalJobStarter.executePendingUI(...)`.

Relevant files:
- `utils/workflow_orchestrator.dart`
- `utils/global_job_starter.dart`
- `widgets/job_tile.dart`

---

## Final Verdict
**All listed acceptance criteria are fully met in the provided context.**

No coding adjustments are required based on this review.