## Review Report — Acceptance Criteria Compliance

### Overall verdict
All listed acceptance criteria are **fully met** in the provided `/lib/**/*.dart` snapshot.

---

### Criterion-by-criterion verdicts

1. **Dedicated override-config model in `project_config.dart` with required 4 fields + complete serialization**  
✅ **Met**  
- `ProjectConfigOverride` defines:
  - `overrideAdditionalAiInstructions` (bool)
  - `additionalAiInstructions` (String)
  - `overrideAllowedFileExtensions` (bool)
  - `allowedFileExtensions` (List<String>)
- `toJson()` always writes all four keys (non-null schema shape).  
**Ref:** `lib/modules/code_assistant_page/utils/project_config.dart` (`ProjectConfigOverride`)

2. **Hierarchical scope merge logic for `additionalAiInstructions` and `allowedFileExtensions` independently with override booleans + root fallback**  
✅ **Met**  
- `getEffectiveResolvedConfig(...)` collects overrides from scope upward.
- It resolves each overridable property in separate loops:
  - first matching `overrideAdditionalAiInstructions == true`
  - first matching `overrideAllowedFileExtensions == true`
- Falls back to root `.ai_shaper.json` values if unresolved.  
**Ref:** `project_config.dart` (`getEffectiveResolvedConfig`, `_collectOverridesFromScopeToRootExclusive`)

3. **Root-level `.ai_shaper_override.json` explicitly ignored**  
✅ **Met**  
- Override collection loop stops before root (`while ... && !_samePath(current, root)`).  
**Ref:** `project_config.dart` (`_collectOverridesFromScopeToRootExclusive`)

4. **Non-overridable fields always from root config (`projectName`, `projectKind`, `coreProjectFolderName`)**  
✅ **Met**  
- `ResolvedProjectConfig` getters for these fields always proxy `rootConfig`.  
**Ref:** `project_config.dart` (`ResolvedProjectConfig` getters)

5. **`ProjectConfigProvider` exposes scope-aware methods for context set/get/validation**  
✅ **Met**  
- Scope-aware methods present:
  - `setCurrentForRoot(..., scopeFolderPath)`
  - `getEffectiveResolvedConfig(..., scopeFolderPath)`
  - `getAllowedFileExtensions(..., scopeFolderPath)`
  - `getAdditionalAiInstructions(..., scopeFolderPath)`
  - `isAllowedExtension(..., scopeFolderPath)`  
**Ref:** `project_config.dart` (`ProjectConfigProvider`)

6. **Scope-aware extension validation no longer hardcodes markdown allowance**  
✅ **Met**  
- `isAllowedExtension` derives from effective scoped config only; no markdown exception.  
**Ref:** `project_config.dart` (`isAllowedExtension`)

7. **`ProjectConfigEditorPage.show` + constructor accept/use scope context; load shows merged effective values + provenance**  
✅ **Met**  
- `show(..., scopeFolderPath)` and widget constructor both accept scope.
- `_loadConfig()` uses `getEffectiveResolvedConfig(..., scopeFolderPath)`.
- Effective values and source paths displayed in `_buildEffectivePreviewCard`.  
**Ref:** `lib/modules/code_assistant_page/widgets/project_config_editor_page.dart`

8. **Editor UI source labeling/switching for multi-source; simplified mode for single-source relevance**  
✅ **Met**  
- Source model (`_ConfigSource`) with type/label.
- Source switcher shown only when `_sources.length > 1`.
- Single-source mode naturally used when only root source exists.  
**Ref:** `project_config_editor_page.dart` (`_ConfigSource`, `_buildSourceSwitcherCard`, `_loadConfig`)

9. **Editor always offers root source; default edit focus to found override when present**  
✅ **Met**  
- Root source always inserted into `_sources`.
- Selected source defaults to nearest found override if available.  
**Ref:** `project_config_editor_page.dart` (`_loadConfig`)

10. **Override edit mode has two override checkboxes + value editors; save validation behavior correct**  
✅ **Met**  
- Two checkboxes present in override editor.
- Save blocks `overrideAllowedFileExtensions=true` with empty list.
- Empty text allowed for `overrideAdditionalAiInstructions=true`.  
**Ref:** `project_config_editor_page.dart` (`_buildOverrideEditor`, `_saveOverrideConfig`)

11. **Saving override writes `.ai_shaper_override.json` at selected override source; root save remains `.ai_shaper.json`**  
✅ **Met**  
- Root save path: `${projectRoot}/.ai_shaper.json`.
- Override save uses selected source `filePath` and `ProjectConfigOverride.saveToFile(...)` with full schema serialization.  
**Ref:** `project_config_editor_page.dart`, `project_config.dart`

12. **`code_assistant_page.dart` computes explicit active scopes (generic vs orchestration), passes scope into config setup before AI calls, and opens editor with scope**  
✅ **Met**  
- Generic/orchestration scope resolution separated:
  - `_resolveGenericScopeFolder`
  - `_resolveOrchestrationScopeFolder`
- Scope applied via `ProjectConfigProvider.setCurrentForRoot(..., scopeFolderPath)` before job execution.
- Config editor opened with scope via `ProjectConfigEditorPage.show(..., scopeFolderPath)`.  
**Ref:** `lib/modules/code_assistant_page/code_assistant_page.dart`

13. **Plan-comment scan starts from active scope and uses scoped allowed extensions**  
✅ **Met**  
- `_planFromComments()` computes scope and passes it to `_projectContainsPlanComments`.
- Scan root is scope-based, and allowed extensions are fetched scope-aware.  
**Ref:** `code_assistant_page.dart` (`_planFromComments`, `_projectContainsPlanComments`)

14. **`project_snapshot_builder.dart` structured snapshot uses scope-aware extension filtering and aligned traversal root**  
✅ **Met**  
- `buildStructuredCoreSnapshot(..., explicitCorePath, scopeFolderPath)` supports explicit active scope/core traversal root.
- Extension checks call `ProjectConfigProvider.isAllowedExtension(..., scopeFolderPath)`.  
**Ref:** `lib/modules/code_assistant_page/utils/project_snapshot_builder.dart`

15. **`plan_host_scope_guard.dart` scope-aware policy resolution + optional scope APIs**  
✅ **Met**  
- `filterPlanTasks` and `inspectTargetPath` accept `scopeFolderPath`.
- Policy resolution uses scope-aware provider methods for core folder and allowed extensions.  
**Ref:** `lib/modules/editor_browser/data/utils/plan_host_scope_guard.dart`

16. **OpenAI + Gemini data sources derive plan/review constraints from scoped resolution**  
✅ **Met**  
- Both data sources resolve `scopeFolderPath` from provider and fetch scoped:
  - core folder
  - allowed extensions
- Used when creating plan/review payloads.  
**Ref:**
- `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart`
- `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart`

17. **`workflow_orchestrator.dart` refreshes provider state in scope-aware mode for orchestration/resume**  
✅ **Met**  
- `_refreshScopedConfig(..., scopeFolderPath)` is used throughout run/resume paths before update/review/apply operations.  
**Ref:** `lib/modules/code_assistant_page/utils/workflow_orchestrator.dart`

18. **`job_manager.dart` non-image auto-commit core-folder gating uses effective core-folder resolution (incl. override-core behavior)**  
✅ **Met**  
- `_hasChangesInsideEffectiveCoreFolder` gets current scope and resolves effective core folder through provider (`getCoreProjectFolderPath`), then gates commit by changed files within that folder.  
**Ref:** `lib/modules/code_assistant_page/utils/job_manager.dart`

---

## Impossible-to-check criteria
None. All acceptance criteria were verifiable within the provided `/lib/**/*.dart` scope.
