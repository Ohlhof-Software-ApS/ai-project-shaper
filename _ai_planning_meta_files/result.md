## Review Report — Acceptance Criteria Compliance

### 1) `project_config.dart` override-config model + full serialization schema
**Verdict: ✅ Met**
- `ProjectConfigOverride` is present in `lib/modules/code_assistant_page/utils/project_config.dart`.
- It defines:
  - `overrideAdditionalAiInstructions` (bool)
  - `additionalAiInstructions` (String)
  - `overrideAllowedFileExtensions` (bool)
  - `allowedFileExtensions` (List<String>)
- `toJson()` always writes all four keys with non-null values.

### 2) Hierarchical scope merge with independent per-property override flags
**Verdict: ✅ Met**
- Implemented in `ProjectConfigProvider.getEffectiveResolvedConfig(...)`.
- Upward walk is done via `_collectOverridesFromScopeToRootExclusive(...)`.
- `additionalAiInstructions` and `allowedFileExtensions` are resolved independently, each honoring its own override boolean and falling back to root config when unresolved.

### 3) Root-level `.ai_shaper_override.json` must be ignored
**Verdict: ✅ Met**
- `_collectOverridesFromScopeToRootExclusive(...)` stops before root (`while ... && !_samePath(current, root)`), so root override file is never considered.

### 4) Non-overridable fields must remain root-sourced
**Verdict: ✅ Met**
- `ResolvedProjectConfig.projectName`, `projectKind`, `coreProjectFolderName` are derived from `rootConfig` only.

### 5) Scope-aware provider APIs (set context / resolve merged / allowed / additional / validate)
**Verdict: ✅ Met**
- `ProjectConfigProvider` exposes scope-aware methods with optional `scopeFolderPath`:
  - `setCurrentForRoot(...)`
  - `getEffectiveResolvedConfig(...)`
  - `getAllowedFileExtensions(...)`
  - `getAdditionalAiInstructions(...)`
  - `isAllowedExtension(...)`

### 6) Extension validation no longer hardcodes markdown allowance
**Verdict: ✅ Met**
- `ProjectConfigProvider.isAllowedExtension(...)` checks only effective configured extensions; no markdown special-case bypass exists.

### 7) Config editor accepts scope + displays merged effective values and provenance for overridable fields
**Verdict: ⚠️ Partially Met**
- Scope plumbing is implemented (`ProjectConfigEditorPage.show`, constructor, load via scoped `getEffectiveResolvedConfig`).
- Provenance is shown for both overridable properties.
- **Gap:** Effective merged value display is complete for `allowedFileExtensions` (chips), but **effective `additionalAiInstructions` value is not shown** in the effective preview section (only source path shown).

### 8) Editor source labeling/switching + simplified single-source mode
**Verdict: ✅ Met**
- Source objects include explicit labels (`Root config`, `Override (...)`).
- Source switcher shown when multiple sources exist (`_sources.length > 1`), hidden in single-source mode.

### 9) Root always editable + default focus to found override
**Verdict: ✅ Met**
- Root source is always added to `_sources`.
- If nearest override exists, `_selectedSourceId` defaults to that override.

### 10) Override edit mode checkbox rules
**Verdict: ✅ Met**
- Override UI includes both override checkboxes and corresponding value editors.
- Save validation blocks empty list when `overrideAllowedFileExtensions == true`.
- Empty text is allowed when `overrideAdditionalAiInstructions == true`.

### 11) Saving override writes `.ai_shaper_override.json` full schema; root save remains `.ai_shaper.json`
**Verdict: ✅ Met**
- Override save path goes through `ProjectConfigOverride.saveToFile(...)`.
- Root save writes `${projectRoot}/.ai_shaper.json`.

### 12) `code_assistant_page.dart` explicit generic vs orchestration scope and scoped editor open
**Verdict: ✅ Met**
- Separate scope resolution paths exist (`_resolveGenericScopeFolder`, `_resolveOrchestrationScopeFolder`).
- Scope is set before AI calls (`_prepareGenericScopeAndRefresh`, `_prepareOrchestrationScopeAndRefresh`, `_startJob` scope param).
- Config editor opens with scope context (`ProjectConfigEditorPage.show(... scopeFolderPath: ...)`).

### 13) Plan-comment scanning starts from active scope and uses scoped allowed extensions
**Verdict: ⚠️ Partially Met**
- Scan root now uses active scope (`_planFromComments` + `_projectContainsPlanComments(scanRootPath: scopeForScan)`).
- **Gap:** `_projectContainsPlanComments(...)` unions scoped allowed extensions with hardcoded `fallbackScanExtensions`, which weakens scoped extension policy semantics.

### 14) `project_snapshot_builder.dart` scope-aware extension filtering + scope/core aligned traversal root
**Verdict: ✅ Met**
- Uses scoped extension checks (`ProjectConfigProvider.isAllowedExtension(... scopeFolderPath: ...)`).
- Traversal root is resolved from explicit core/scope or scoped core resolver.

### 15) `plan_host_scope_guard.dart` scope-aware policy + optional scope APIs
**Verdict: ✅ Met**
- `filterPlanTasks(...)` and `inspectTargetPath(...)` accept optional `scopeFolderPath`.
- Policy resolution uses scoped effective config and scoped core resolution.

### 16) OpenAI/Gemini plan/review constraints from scoped config
**Verdict: ✅ Met**
- Both `openai_data_source.dart` and `gemini_data_source.dart` fetch `coreFolder` + `allowedFileExtensions` via scoped provider resolution (`getCurrentScopeFolderPath` + scoped getter calls).

### 17) `workflow_orchestrator.dart` refreshes scoped provider state during orchestration/resume
**Verdict: ✅ Met**
- `_refreshScopedConfig(...)` is called throughout auto-cycle and resume paths before apply/update/review steps.

### 18) `job_manager.dart` non-image auto-commit gating uses effective core folder resolution
**Verdict: ✅ Met**
- `_hasChangesInsideEffectiveCoreFolder(...)` resolves core via `ProjectConfigProvider.getCoreProjectFolderPath(...)` with current scope context and override-core behavior.

---

## Impossible-to-check Acceptance Criteria
None. All listed criteria were checkable within the provided Dart code under `lib/`.
