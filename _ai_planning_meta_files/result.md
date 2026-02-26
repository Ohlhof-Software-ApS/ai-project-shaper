## QA Review Report — Agentic QA Runtime / Installer Refactor

### Overall verdict
✅ **All listed acceptance criteria are implemented in the provided snapshot.**

---

### 1) Runtime templates source resolution uses AI Shaper root, not target root
**Verdict: ✅ Met**

- `QaRuntimeInstaller` defaults `templateProjectRoot` to `kAiShaperProjectRootPath` and resolves source from `templateSourceRootRelativePath` (`lib/qa_runtime_templates`).
- In agentic flow, installer is explicitly constructed with `templateProjectRoot: kAiShaperProjectRootPath`.

**References:**
- `lib/modules/code_assistant_page/utils/qa_runtime_installer.dart`
- `lib/constants.dart`
- `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart`

---

### 2) Installer aborts early if source folder/files missing; no silent fallback to target root
**Verdict: ✅ Met**

- `_resolveSourceRoot()` throws a clear `StateError` if source folder is missing.
- `_validateTemplateSources()` throws with explicit missing file list before install loop.
- No fallback path to target root is implemented.

**References:**
- `lib/modules/code_assistant_page/utils/qa_runtime_installer.dart`

---

### 3) Non-Flutter targets are refused before runtime install/execution
**Verdict: ✅ Met**

- `runAgenticQaFlow()` checks for `pubspec.yaml` via `_isFlutterTargetProject()`.
- On failure: emits phase `error` with explicit message and returns before `install_start` / runtime execution.

**References:**
- `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart`

---

### 4) `flutter drive` includes provider/runtime define injection
**Verdict: ✅ Met**

- Agentic runtime command appends `--dart-define=...` values from `_buildRuntimeDefineArgs()`.
- Includes provider, model, verbosity, max tokens, thinking level, endpoint overrides, scenario/goal/session, and API keys (when available).

**References:**
- `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart`
- `lib/modules/code_assistant_page/models/qa_agentic_settings.dart`

---

### 5) Agentic QA settings are configurable in UI and passed through correctly
**Verdict: ✅ Met**

- Settings dialog exposes provider/model/verbosity/tokens/thinking/endpoint overrides.
- Saved values update `_agenticQaSettings` and are passed into orchestrator as `runtimeSettings`.
- Orchestrator uses those values for define injection.

**References:**
- `lib/modules/code_assistant_page/code_assistant_page.dart`
- `lib/modules/code_assistant_page/models/qa_agentic_settings.dart`
- `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart`

---

### 6) Template registry includes new direct-planning helper files + version bump
**Verdict: ✅ Met**

- Registry includes:
  - `ai_runtime_settings.dart`
  - `ai_runtime_next_action_payload.dart`
  - `ai_runtime_ai_data_source.dart`
  - `ai_runtime_openai_data_source.dart`
  - `ai_runtime_gemini_data_source.dart`
- Runtime version is bumped to `1.4.0`.

**References:**
- `lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart`

---

### 7) Runtime no longer depends on backend planner URL; uses direct provider calls
**Verdict: ✅ Met**

- Runtime loop gets actions through `AiRuntimeAiDataSourceFactory.create(...)`.
- Factory selects OpenAI/Gemini runtime data sources and calls provider APIs directly.
- No backend planner URL usage in execution path.

**References:**
- `lib/qa_runtime_templates/ai_integration_test.dart`
- `lib/qa_runtime_templates/helper/ai_runtime_ai_data_source.dart`
- `lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart`
- `lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart`

---

### 8) `ai_runtime_next_action_payload` validates allowed actions and degrades safely
**Verdict: ✅ Met**

- Explicit allowed action set and strict per-action validation.
- Parse/validation errors route to safe fallback action payloads (`wait`/heuristic) instead of throwing through loop.
- Runtime loop tracks fallback events instead of crashing.

**References:**
- `lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart`
- `lib/qa_runtime_templates/ai_integration_test.dart`

---

### 9) OpenAI planner handling follows project’s known Responses style
**Verdict: ✅ Met**

- Uses Responses-style payload (`instructions`, `input`, `text.format.json_schema`, strict schema).
- Includes reasoning + verbosity settings.
- Extraction logic mirrors existing approach (`output -> content -> json`, with text JSON fallback).

**References:**
- `lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart`
- `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart`
- `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart`

---

### 10) Gemini planner handling follows project’s known `generateContent` style
**Verdict: ✅ Met**

- Uses `system_instruction`, `contents`, `generationConfig.responseMimeType/responseJsonSchema`.
- Extraction logic reads `candidates -> content -> parts -> text` and parses embedded JSON object.

**References:**
- `lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart`
- `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart`
- `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart`

---

### 11) Runtime markers and artifact persistence remain intact
**Verdict: ✅ Met**

- Runtime emits `AI_SHAPER_RUNTIME_EVENT:` and final `AI_SHAPER_RUNTIME_REPORT:`.
- Driver emits screenshot marker `AI_SHAPER_SCREENSHOT:`.
- Runtime writes JSON report under `integration_test/qa_runtime_reports`.
- Orchestrator parses markers and persists structured agentic report artifacts.

**References:**
- `lib/qa_runtime_templates/ai_integration_test.dart`
- `lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart` (driver template)
- `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart`
- `lib/modules/code_assistant_page/utils/qa_agentic_report_builder.dart`

---

### 12) Install/manifest reports still track created/updated/skipped correctly and flow remains runnable from UI
**Verdict: ✅ Met**

- Installer records per-file statuses (`created`, `updated`, `skipped`, `failed`) and computes summary counts.
- Writes runtime manifest (`.ai_shaper_qa_runtime.json`) and dedicated install report artifacts.
- `Run Agentic QA` flow installs runtime then executes exploratory run using installed target files.

**References:**
- `lib/modules/code_assistant_page/utils/qa_runtime_installer.dart`
- `lib/modules/code_assistant_page/utils/qa_runtime_install_report.dart`
- `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart`

---

## Final assessment
✅ **Criteria satisfied end-to-end in current implementation snapshot.**
