# Applied tasks report

- Applied tasks: 7
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/project_config.dart
  - Update `ProjectConfig` to exclusively use `coreProjectFolderNames`. Remove any fallback logic that defaults to `['lib']` if it's empty (keep it empty). Ensure `resolveActiveConfigSnapshot` strictly throws if `normalizedFolders` is empty, avoiding graceful fallbacks. Remove `setOverrideCoreProjectFolder` from the API as it's no longer used.
- lib/modules/code_assistant_page/utils/job_models.dart
  - Add `final ProjectConfigSnapshot configSnapshot;` and `final bool autoWarnEnabled;` to the `GenerationJob` constructor and class. Remove any properties or logic that rely on dynamically fetching scopes. Remove `basePathSnapshot` parameter from the constructor and instead initialize it via `configSnapshot.projectRootPath`.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Update `AiCodeJobManager.startJob` and `rerunJob` to require `ProjectConfigSnapshot configSnapshot` and `bool autoWarnEnabled = false`. Initialize the `GenerationJob` with these values. In `_run()`, use `job.configSnapshot.activeFolderAbsPaths` for `res.saveToDisk(..., scopeFolderPaths: ...)` and `_hasChangesInsideEffectiveWriteScopes`, eliminating the need to look up config or global scopes dynamically.
- lib/modules/code_assistant_page/utils/global_job_starter.dart
  - Remove `_groupScopesById`, `registerGroupScopes`, `clearGroupScopes`, and `getGroupScopes` from `GlobalJobStarter`. Update `startSubJob` to require `ProjectConfigSnapshot configSnapshot` and `bool autoWarnEnabled = false` and pass them to `manager.startJob`. Update `runPlanWorkflowAuto` and `watchAndMaybeResume` to use the `planJob.configSnapshot` directly.
- lib/modules/code_assistant_page/utils/project_snapshot_builder.dart
  - Update `ProjectSnapshotBuilder.buildStructuredCoreSnapshot` to accept `ProjectConfigSnapshot configSnapshot` instead of `rootPath` and `scopeFolderPaths`. Iterate over `configSnapshot.folderPolicies` to collect directories and use `policy.effectiveAllowedFileExtensions` to filter valid files.
- lib/modules/code_assistant_page/utils/task_applicator.dart
  - Update `TaskApplicator.apply` and `locateFilePathSmart` to accept `ProjectConfigSnapshot configSnapshot` instead of `scopeFolderPaths`. Use `configSnapshot.activeFolderAbsPaths` for scope boundaries.
- lib/modules/editor_browser/data/utils/plan_host_scope_guard.dart
  - Refactor `PlanHostScopeGuard.filterPlanTasks` and `inspectTargetPath` to accept `ProjectConfigSnapshot configSnapshot` instead of `projectRoot` and `scopeFolderPaths`. Remove `_resolvePolicy` entirely and directly use `configSnapshot.folderPolicies` to determine absolute paths and allowed extensions for filtering.

