## Review Report

### Overall verdict
**Partially met**. The core scoped override model and merge logic in `project_config.dart` are largely implemented, but the end-to-end scope propagation (editor, runtime flows, orchestration, guards, snapshots, provider consumers) is incomplete.

---

### Criterion-by-criterion verdicts

1. **`project_config.dart` defines dedicated override model for `.ai_shaper_override.json` with the 2 bool flags + 2 value fields and complete serialization schema**  
   **Verdict: ✅ Met**  
   **Refs:** `ProjectConfigOverride` in `lib/modules/code_assistant_page/utils/project_config.dart` (`overrideAdditionalAiInstructions`, `additionalAiInstructions`, `overrideAllowedFileExtensions`, `allowedFileExtensions`, `toJson()` writes all four keys).

2. **Scope hierarchical merge resolves `additionalAiInstructions` and `allowedFileExtensions` independently with per-property override booleans and root fallback**  
   **Verdict: ✅ Met**  
   **Refs:** `ProjectConfigProvider.getEffectiveResolvedConfig(...)` in `project_config.dart`; separate loops for additional instructions and allowed extensions, each honoring its own override flag, with root fallback.

3. **Root-level `.ai_shaper_override.json` is ignored**  
   **Verdict: ✅ Met**  
   **Refs:** `_collectOverridesFromScopeToRootExclusive(...)` stops before root (`while ... && !_samePath(current, root)`).

4. **Non-overridable fields (`projectName`, `projectKind`, `coreProjectFolderName`) remain sourced from root config only**  
   **Verdict: ✅ Met**  
   **Refs:** `ResolvedProjectConfig` getters (`projectName`, `projectKind`, `coreProjectFolderName`) all delegate to `rootConfig`.

5. **`ProjectConfigProvider` exposes scope-aware methods for setting context, effective merged config retrieval, allowed extensions, additional instructions, extension validation**  
   **Verdict: ✅ Met**  
   **Refs:** `setCurrentForRoot(..., scopeFolderPath)`, `getEffectiveResolvedConfig(..., scopeFolderPath)`, `getAllowedFileExtensions(..., scopeFolderPath)`, `getAdditionalAiInstructions(..., scopeFolderPath)`, `isAllowedExtension(..., scopeFolderPath)`.

6. **Scope-aware extension validation no longer hardcodes markdown as always allowed**  
   **Verdict: ✅ Met**  
   **Refs:** `ProjectConfigProvider.isAllowedExtension(...)` uses only effective allowed-extension set; no markdown bypass.

7. **`ProjectConfigEditorPage.show`/constructor accept scope context; load shows merged effective values + provenance**  
   **Verdict: ❌ Not met**  
   **Refs:** `lib/modules/code_assistant_page/widgets/project_config_editor_page.dart` only accepts `projectRootPath`; `_loadConfig()` reads only root `.ai_shaper.json`; no merged scope resolution/provenance display.

8. **Editor UI source labeling + source switching for multi-source mode, single-source simplification otherwise**  
   **Verdict: ❌ Not met**  
   **Refs:** Same file; no source model/switch UI, no root+override source labels.

9. **Editor always includes root as editable source; default edit focus to found override source when present**  
   **Verdict: ❌ Not met**  
   **Refs:** Same file; only root editing exists.

10. **Override edit mode includes two override checkboxes + value editors; validation rules (extensions non-empty when override true, instructions may be empty)**  
   **Verdict: ❌ Not met**  
   **Refs:** Same file; no override mode or override validation logic.

11. **Saving override writes `.ai_shaper_override.json` to selected override source with full schema; root save still writes `.ai_shaper.json`**  
   **Verdict: ❌ Not met**  
   **Refs:** Same file; save path always root `.ai_shaper.json`.

12. **`code_assistant_page.dart` computes explicit active scope (generic vs orchestration), sets config with scope before AI calls, opens editor with scope**  
   **Verdict: ❌ Not met**  
   **Refs:** `setCurrentForRoot(...)` is called without scope in `_startJob` and `_startPlanWorkflow`; orchestration override-core is applied **after** config refresh; `_openProjectConfigEditor()` passes no scope.

13. **Plan-comment scanning in `code_assistant_page.dart` starts from active scope and uses scoped allowed extensions**  
   **Verdict: ❌ Not met**  
   **Refs:** `_planFromComments()` calls `_projectContainsPlanComments(root)` with project root; `_projectContainsPlanComments` traverses from root and calls `getAllowedFileExtensions(rootPath)` without scope.

14. **`project_snapshot_builder.dart` uses scope-aware extension filtering and traversal root aligned to active scope/core context**  
   **Verdict: ❌ Not met**  
   **Refs:** `buildStructuredCoreSnapshot(...)` has no scope parameter; `isAllowedExtension(base, path)` called without scope; root/core resolution not scope-context aware.

15. **`plan_host_scope_guard.dart` policy resolution is scope-aware with optional scope input on filtering/inspection APIs**  
   **Verdict: ❌ Not met**  
   **Refs:** `filterPlanTasks` / `inspectTargetPath` have no `scopeFolderPath`; `_resolvePolicy` uses root-centric config and non-scoped provider calls.

16. **OpenAI + Gemini plan/review constraints (core folder + allowed extensions) derived from scope-aware config, not root-only assumptions**  
   **Verdict: ❌ Not met**  
   **Refs:**  
   - `openai_data_source.dart`: `planImplementation` / `reviewImplementation` use `getCoreProjectFolderPath(currentGlobalEditorRootPath)` + `getAllowedFileExtensions(currentGlobalEditorRootPath)` without scope.  
   - `gemini_data_source.dart`: same pattern.

17. **`workflow_orchestrator.dart` refreshes provider in scope-aware mode for orchestration/retry/resume paths**  
   **Verdict: ❌ Not met**  
   **Refs:** `_startWithRetries` and `resumeFromJob` call `setCurrentForRoot(root)` without scope; snapshot and guard calls are also scope-unaware.

18. **`job_manager.dart` non-image auto-commit core-folder gating uses effective core-folder resolution (including override-core behavior), not static root config**  
   **Verdict: ❌ Not met**  
   **Refs:** `_hasChangesInsideCoreFolder(...)` reads `ProjectConfig.loadFor(rootPath)` and compares against static `coreProjectFolderName`; does not use effective provider-based core resolution or override-core map.

---

### Acceptance criteria impossible to check
**None identified.** All listed criteria are checkable within the provided `lib/**/*.dart` snapshot.
