## Review Result: Structured Context + Plan/QA Refactor

I reviewed the provided codebase focusing on the planning/update/review/QA flows across `AiDataSource`, OpenAI, Gemini, UI entrypoints, and orchestrators.

### What I inspected
- **Contracts / interfaces**
  - `lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart`
- **OpenAI provider + payload construction**
  - `.../open_ai_impl/openai_data_source.dart`
  - `.../open_ai_impl/open_ai_request_payload.dart`
  - `.../open_ai_impl/coding_ai_requests_payloads.dart`
  - `.../open_ai_impl/qa_ai_requests_payloads.dart`
- **Gemini provider + payload construction**
  - `.../gemini_data_source_impl/gemini_data_source.dart`
  - `.../gemini_data_source_impl/gemini_request_payload.dart`
  - `.../gemini_data_source_impl/gemini_payloads.dart`
- **Normalization + snapshot builders**
  - `.../utils/structured_input_normalizer.dart`
  - `.../utils/project_snapshot_builder.dart`
  - `.../models/project_snapshot_context.dart`
- **UI plan entrypoints + conversation attachment**
  - `lib/modules/code_assistant_page/code_assistant_page.dart`
  - `.../services/code_file_import_service.dart`
  - `.../utils/conversation_manager.dart`
- **Orchestration boundary checks**
  - `.../utils/workflow_orchestrator.dart`
  - `.../utils/qa_workflow_orchestrator.dart`

---

## Acceptance Criteria Evaluation

### 1) `AiDataSource` + providers compile with optional structured-context params and legacy callers still work
**Status: ✅ Met**

- `AiDataSource` now exposes optional `ProjectSnapshotContext?` on targeted methods:
  - `continueCode`, `evaluateCode`, `planImplementation`, `reviewImplementation`,
  - `reviewTests`, `implementTests`, `planQaUpdates`, `reviewTestImplementation`.
- OpenAI implementation (`openai_data_source.dart`) and Gemini implementation (`gemini_data_source.dart`) implement these signatures.
- Backward compatibility is preserved because all added parameters are optional and callers can still pass only legacy `input`.
- `StructuredInputNormalizer.normalize(...)` safely supports legacy monolithic input when structured context is absent.

### 2) OpenAI plan/update/review/QA payloads use distinct file entries (not only monolithic snapshot)
**Status: ✅ Met**

- `OpenAiRequestPayload.toJson()` adds one `input_text` item **per attached file** via `projectFiles`.
- It also supports splitting legacy monolithic input via `InputEntrySplitter.splitToEntries(...)`.
- OpenAI datasource methods for target flows pass structured context into payloads:
  - `planImplementation`, `continueCode`, `reviewImplementation`, `reviewTests`, `implementTests`, `planQaUpdates`, `reviewTestImplementation`.
- `_buildStructuredPayloadContext(...)` in `openai_data_source.dart` maps `coreFiles` -> `projectFiles`, and note/tests/assets into separate `contextSections`.

### 3) Gemini payload `parts` include per-file entries + separate optional tests/assets/note/history
**Status: ✅ Met**

- `GeminiRequestPayload.toJson()` appends:
  - one `parts` text entry per `projectFiles` item,
  - separate `parts` entries for each `contextSections` item,
  - plus split input entries from legacy monolithic text if present.
- Conversation history is normalized and attached as separate prior `contents` messages via `_normalizeConversationHistory(...)`.
- Gemini datasource (`gemini_data_source.dart`) consistently passes structured context for targeted plan/update/review/QA methods through `_buildStructuredPayloadContext(...)`.

### 4) “Plan implementation from prompt” no longer depends on one huge `fullContext`
**Status: ✅ Met**

- In `code_assistant_page.dart` (`_planFromPrompt`), planning now builds `ProjectSnapshotContext` via `ProjectSnapshotBuilder.buildProjectSnapshotContext(...)` and sends it as structured attachments.
- It does not assemble a single `fullContext` string as mandatory input.
- `StructuredInputNormalizer` also detaches `//PLAN` request text into a dedicated context note (`## PLAN REQUEST`) when applicable.

### 5) File-picker plan flow sends selected files as structured attachments
**Status: ✅ Met**

- `CodeFileImportService.buildPromptFromPickedFiles(...)` now returns both:
  - legacy `prompt` (for fallback), and
  - `structuredFiles` (`List<ProjectFile>`).
- In `code_assistant_page.dart` file-picker plan action:
  - selected files are wrapped into `ProjectSnapshotContext(coreFiles: result.structuredFiles, ...)` and passed into `planImplementation(...)`.
  - fallback to legacy prompt only occurs when structured files are unavailable.

### 6) Conversation references are attached to plan-generation request for both plan entrypoints
**Status: ✅ Met**

- Prompt-plan (`_planFromPrompt`) calls `_buildSelectedConversationHistoryJsonForPlan()` and forwards `conversationHistoryJson` into `planImplementation(...)`.
- Picker-plan flow does the same before invoking `planImplementation(...)`.

### 7) Conversation history is NOT attached to subsequent orchestration steps
**Status: ✅ Met**

- `WorkflowOrchestrator.runAutoPlanCycle(...)` invokes:
  - `continueCode(..., projectSnapshotContext: ...)`
  - `reviewImplementation(..., projectSnapshotContext: ...)`
  - without conversation history.
- This boundary is explicit in signatures and call sites; non-plan methods do not pass history.
- QA orchestrator flow (`qa_workflow_orchestrator.dart`) similarly uses structured context for QA jobs without conversation history injection.

### 8) Plan instructions aligned between OpenAI and Gemini incl. tasks↔file index correspondence
**Status: ✅ Met**

- OpenAI: `CreateImplementationPlanRequestPayload` explicitly instructs index matching between `tasks` and `fileNameToAddTheTaskTo`.
- Gemini: `GeminiPayloads.createImplementationPlan(...)` includes equivalent planning intent and explicit strict index alignment instruction.
- Both plan schemas include `result`, `tasks`, `fileNameToAddTheTaskTo`, `acceptanceCriteria`.

### 9) Generic Assistant conversation behavior remains intact
**Status: ✅ Met**

- UI generic flow in `code_assistant_page.dart` still:
  - loads/creates conversation,
  - appends prompt/answer to conversation files,
  - includes selected conversation history and optional project access snapshot,
  - supports provider switching.
- OpenAI and Gemini `genericPrompt(...)` both support `conversationHistoryJson` + structured snapshot context.

### 10) Workflow and QA orchestrators still run with structured context and preserve git summary/branch behavior
**Status: 🟡 Partially met (by code inspection, but weak verification)**

- Structurally, code is in good shape:
  - `WorkflowOrchestrator` uses structured snapshot contexts for update/review steps.
  - Git branch handling and final summary creation still exist (`GitWorkflowContext`, `GitSummaryService`).
  - `QaWorkflowOrchestrator` also uses structured context in planning/implementation/review updates.
- However, there is no robust automated harness in this submission proving these paths end-to-end after refactor.

### 11) Regression tests/harness cover structured payload mapping and conversation scoping; fail on history leaks
**Status: ❌ Not met**

- I did not find regression tests validating:
  - OpenAI structured payload mapping (per-file entries + context sections),
  - Gemini structured payload mapping (`parts` granularity),
  - history scoping rule (present for plan, absent for non-plan jobs).
- This is the major remaining gap.

### 12) No null/typing regressions in plan flows; safe fallback when structured context unavailable
**Status: ✅ Met**

- `_planFromPrompt` catches snapshot build failures and falls back to input-only planning mode.
- `StructuredInputNormalizer` handles null/empty contexts safely and preserves legacy inputs.
- OpenAI/Gemini payload builders handle null `projectFiles`, `contextSections`, and history gracefully.

---

## Overall Conclusion
Most functional acceptance criteria are implemented and consistent across OpenAI/Gemini, UI entrypoints, and orchestration boundaries. The primary missing piece is **automated regression coverage** for structured payload mapping and strict conversation-history scoping rules.