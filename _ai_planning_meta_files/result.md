## Code Review Against Acceptance Criteria

### Overall verdict
**Not complete.** The implementation makes progress in `ProjectConfig` and parts of `ProjectSnapshotBuilder`, `PlanHostScopeGuard`, and generated-code persistence, but several core acceptance criteria remain unmet. The largest gaps are: the config editor is still single-folder and saves root config to `.ai_shaper.json`; jobs/orchestration do not store/reuse an immutable `ProjectConfigSnapshot`; several workflow paths still fall back to active/current config or hard-coded `lib`; save-plan and marker cleanup are not scoped; OpenAI/Gemini prompt-scope resolution catches config errors and retries with active/root config.

---

## Criterion-by-criterion verdicts

1. **Root config editor edits `coreProjectFolderNames` as a list** — **Fail**  
   `ProjectConfig` supports `coreProjectFolderNames`, but `ProjectConfigEditorPage` still loads/saves only `rootCfg.coreProjectFolderName`, uses a single dropdown/custom text controller, and writes `coreProjectFolderNames: [coreFolder]` in `_saveRootConfig()`.

2. **Config editor accepts nested project-relative folders and rejects invalid paths** — **Fail**  
   `ProjectConfigProvider._normalizeConfiguredFolderPath()` supports nested paths, but it collapses repeated separators before checking empty segments and strips trailing separators, so paths with empty segments can be accepted after normalization. `ProjectConfigEditorPage._validateCoreFolderName()` explicitly rejects any `/` or `\`, so nested paths cannot be entered through the UI.

3. **Saving named active root config writes to named file path, not `.ai_shaper.json`** — **Fail**  
   `ProjectConfigEditorPage._saveRootConfig()` always writes `File('${widget.projectRootPath}/.ai_shaper.json')`, ignoring the selected root source path. Saving while a named config such as `.ai_shaper_frontend.json` is active can overwrite the default config.

4. **UI supports listing/switching/creating configs, opening new config, showing full/truncated active config labels** — **Partial**  
   `ProjectConfigEditorPage` lists/switches configs and creates named configs via `ProjectConfigProvider.createNamedConfigFromDefault()`. The app bar truncates to 6 chars + `...` in `AiCodeAssistantPage`. The editor shows `Active Config: ${_resolved!.configName}`. However, because saving named root config writes to `.ai_shaper.json`, the workflow is not functionally correct.

5. **No user-facing/workflow-driving pick-scope-folder override remains** — **Fail**  
   Old state/methods remain in `AiCodeAssistantPage`: `_displayCoreFolder`, `_updateDisplayCoreFolder`, `_resolveGenericScopeFolder`, `_prepareGenericScopeAndRefresh`, and calls to `ProjectConfigProvider.setOverrideCoreProjectFolder()`. `ProjectConfigProvider.setOverrideCoreProjectFolder()` is now a no-op, but the old current-scope workflow is still referenced and used.

6. **Every code snapshot flow attaches files only from captured config folder list** — **Partial / Fail**  
   `AssistantWorkflowService.startPlanWorkflow()` and project discussion use `resolveActiveConfigSnapshot()` and pass `snapshot.activeFolderAbsPaths` to `ProjectSnapshotBuilder`. However, child orchestration phases later call `ProjectConfigProvider.resolveActiveConfigSnapshot(root)` again in `WorkflowOrchestrator`, so switching active config after workflow start can change policies. There is no immutable job/group snapshot.

7. **Plan filtering, task application, generated persistence, review/update prompts enforce scoped paths and per-folder extensions** — **Partial**  
   `PlanHostScopeGuard` enforces scope + extension per resolved scope. `CodeUpdateResult` uses strict selected-scope persistence. But `TaskApplicator` and `JobPathResolver` still fall back to root search when scopes are absent, and workflows can lose captured scopes and fall back to current/active config. Persistence does not use a captured snapshot.

8. **`GenerationJob` and/or orchestration registry stores immutable `ProjectConfigSnapshot`** — **Fail**  
   `GenerationJob` has an optional `configSnapshot`, but `AiCodeJobManager.startJob()` does not accept or populate it, `rerunJob()` does not preserve one, and `GlobalJobStarter` stores only `Map<String, List<String>> _groupScopesById`, not config name/path/folder policies/instructions.

9. **Manual auto-loop/resume/rerun/update/review/task-apply/persistence reuse original snapshot and do not fallback to active config** — **Fail**  
   `GlobalJobStarter.runPlanWorkflowAuto()`, `watchAndMaybeResume()`, `WorkflowOrchestrator.resumeFromJob()`, `JobResultViewer._scopeFolderPathsForJob()`, and `AiCodeJobManager._run()` all use group scopes/current scope/active config fallback rather than an immutable captured snapshot.

10. **Switching active config/root after plan start cannot affect child jobs** — **Fail**  
   `WorkflowOrchestrator.runAutoPlanCycle()` resolves a fresh active snapshot at the start of the auto loop. `resumeFromJob()` also resolves active config. `currentGlobalEditorRootPath` and active config changes can affect later jobs where no captured snapshot is stored.

11. **Config/folder failures fail-closed** — **Partial**  
   `resolveActiveConfigSnapshot()` fails for missing config, invalid root JSON, empty folders, missing/unreadable configured folders, and empty allowed extensions. However, override JSON failures in `ProjectConfigOverride.loadForFolder()` are swallowed and converted to `ProjectConfigOverride.empty()`. Several downstream paths still fallback to active/current scope instead of failing when captured scope resolution is missing.

12. **No prompt-scope/guard fallback to hard-coded `lib`, root, first scope, or allow-all** — **Fail**  
   Hard-coded/default fallbacks remain in multiple workflow-relevant places: OpenAI/Gemini `_scopeFoldersString()` returns `'lib'` for empty scopes; `PersistantFileHelper.ensureCorrectRelative()` and `ensureProjectRelative()` return `lib/unknown.dart`; `TaskApplicator` uses `lib/main.dart` / `lib/new_file.dart`; `JobPathResolver` uses `lib/main.dart`; `ProjectConfig.coreProjectFolderName` returns `lib`; `AiCodeAssistantPage` initializes `_displayCoreFolder = 'lib'`.

13. **`ProjectSnapshotBuilder` does not fallback to root, ignore missing folders, or allow-all on extension errors** — **Mostly Pass**  
   `ProjectSnapshotBuilder.buildStructuredCoreSnapshot()` uses active snapshot when no explicit scopes are provided, throws for missing/unreadable selected folders, and rethrows extension-policy lookup errors. It skips unreadable/binary file contents, which is acceptable for individual file read failures. One caveat: if explicit `scopeFolderPaths` are supplied, it traverses those under root rather than first proving they are in the active/captured snapshot; this should be tightened once immutable snapshots are introduced.

14. **OpenAI/Gemini prompt builders use captured scope policies and never retry with root/current active config** — **Fail**  
   Both `OpenAiDataSource._resolvePromptScopes()` and `GeminiDataSource._resolvePromptScopes()` catch `getEffectiveResolvedConfig(projectRoot, scopeFolderPath: rawScope)` errors and retry with `scopeFolderPath: null`. Both also return `'lib'` when no scopes are resolved.

15. **Auto-warn before every job attaching code; modal includes config name, folder list, allowed extensions, snapshot file names** — **Partial**  
   Initial plan and project discussion do auto-warn before job start when `_autoWarn` is enabled, and update/review phases warn before attaching code. The modal/debug text includes config name, folders, union allowed extensions, and file names. It does not show per-folder allowed extension policies, and the feature remains optional via `_autoWarn`. It also does not use immutable captured snapshot metadata.

16. **Cancelling auto-warn prevents job/pre-job side effects and stops orchestration group** — **Partial / Fail**  
   Initial plan auto-warn occurs before git branch creation, so cancelling avoids that side effect. In child phases, `WorkflowOrchestrator` sets `terminatedByCancellation = true` and breaks, but does not call `GlobalJobStarter.markGroupCancelled()`. The group may still auto-resume or proceed to finalization/git summary.

17. **Save Plan validates target file against active config snapshot before writing** — **Fail**  
   `AiCodeAssistantPage._savePlan()` only uses the first configured folder’s allowed extensions and opens a project-root file picker restricted by extension only. It does not verify the selected file is inside any configured folder. `AssistantWorkflowService.savePlan()` writes directly without scope/extension validation.

18. **Marker cleanup limited to active/captured configured folders** — **Fail**  
   `MarkerCommentCleaner.cleanProject()` supports `scopeFolderPaths`, but `AiCodeAssistantPage._confirmAndRunCleanup()` calls it without scopes, so page cleanup scans the whole root. `WorkflowOrchestrator.runAutoPlanCycle()` also calls cleanup without `scopeFolderPaths`, so orchestration can remove markers outside configured folders.

19. **Slash semantics preserved by guards/resolvers/persistence** — **Mostly Pass**  
   `PlanHostScopeGuard`, `PersistantFileHelper.inspectStrictInsideScopes()`, `TaskApplicator`, and `JobPathResolver` generally preserve `/` path semantics and do not sanitize `lib/module_1/file.dart` into a flat underscore path. Remaining concerns come from legacy permissive fallback methods, not the nested path handling itself.

20. **Generated-code persistence remains strict for actual generated code files** — **Partial**  
   `CodeUpdateResult.shouldPersistUsingStrictSelectedScopes()` correctly marks generated code files as strict, and `PersistableResult` skips/reports blocked files. However, `PersistantFileHelper.inspectStrictInsideScopes()` returns allowed when no explicit selected scopes exist, which violates fail-closed behavior if a job reaches persistence without captured scopes.

21. **Allowed extension checks applied per matching configured folder policy** — **Partial**  
   With a `ProjectConfigSnapshot`, `ProjectConfigProvider.isAllowedExtension()` correctly matches by relative path. `PlanHostScopeGuard` also resolves per-scope policies. But many workflows do not pass a captured snapshot and can fall back to current active config or first/current scope.

22. **Multiple configs in project root with sanitized names** — **Partial**  
   Creation uses `ProjectConfigProvider.sanitizeConfigName()` and writes `.ai_shaper_{name}.json`. Listing manually existing configs uses the raw regex group lowercased rather than `sanitizeConfigName`, so sanitization is not fully consistent for discovered files. Saving named config is broken as noted above.

23. **Legacy JSON migration from `coreProjectFolderName` to list; newly saved uses list only** — **Partial**  
   `ProjectConfig.fromJson()` migrates old single `coreProjectFolderName` / `coreFolderName`. New saves use `coreProjectFolderNames`, but the editor saves only a one-item list and cannot preserve multiple folders.

24. **No remaining hard-coded scope fallback affecting plan/update/review/snapshot/task/persistence** — **Fail**  
   Multiple workflow-affecting hard-coded fallbacks remain, especially `'lib'` in OpenAI/Gemini prompt scope strings, `TaskApplicator`, `JobPathResolver`, `PersistantFileHelper`, and legacy current-scope paths in `AiCodeAssistantPage` / `GlobalJobStarter` / `AiCodeJobManager`.

---

## Impossible or not fully checkable from provided snapshot

- I cannot verify actual runtime filesystem cases such as an unreadable configured folder, actual `.ai_shaper*.json` files on disk, or a real config containing `lib/module_1`, `lib/module_2`, and `real_frontend` excluding `lib/module_3`, `bin`, `test`, and `testing_playground`. I reviewed code paths that would control those behaviors.
- I cannot visually verify UI rendering beyond code inspection, but the code clearly shows the app-bar truncation and editor active config label behavior.

---

## Main remaining risks

- Named config saving can overwrite `.ai_shaper.json`.
- Multi-folder config editing is not implemented in the UI.
- Child orchestration jobs can use a different active config than the plan job.
- Save Plan and marker cleanup can modify files outside configured folders.
- Prompt builders and persistence still contain fail-open or hard-coded `lib` fallbacks.