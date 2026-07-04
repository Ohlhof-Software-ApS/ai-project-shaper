Update `ProjectConfig` to exclusively use `coreProjectFolderNames`. Remove any fallback logic that defaults to `['lib']` if it's empty (keep it empty). Ensure `resolveActiveConfigSnapshot` strictly throws if `normalizedFolders` is empty, avoiding graceful fallbacks. Remove `setOverrideCoreProjectFolder` from the API as it's no longer used.

Add `final ProjectConfigSnapshot configSnapshot;` and `final bool autoWarnEnabled;` to the `GenerationJob` constructor and class. Remove any properties or logic that rely on dynamically fetching scopes. Remove `basePathSnapshot` parameter from the constructor and instead initialize it via `configSnapshot.projectRootPath`.

Update `AiCodeJobManager.startJob` and `rerunJob` to require `ProjectConfigSnapshot configSnapshot` and `bool autoWarnEnabled = false`. Initialize the `GenerationJob` with these values. In `_run()`, use `job.configSnapshot.activeFolderAbsPaths` for `res.saveToDisk(..., scopeFolderPaths: ...)` and `_hasChangesInsideEffectiveWriteScopes`, eliminating the need to look up config or global scopes dynamically.

Remove `_groupScopesById`, `registerGroupScopes`, `clearGroupScopes`, and `getGroupScopes` from `GlobalJobStarter`. Update `startSubJob` to require `ProjectConfigSnapshot configSnapshot` and `bool autoWarnEnabled = false` and pass them to `manager.startJob`. Update `runPlanWorkflowAuto` and `watchAndMaybeResume` to use the `planJob.configSnapshot` directly.

Update `ProjectSnapshotBuilder.buildStructuredCoreSnapshot` to accept `ProjectConfigSnapshot configSnapshot` instead of `rootPath` and `scopeFolderPaths`. Iterate over `configSnapshot.folderPolicies` to collect directories and use `policy.effectiveAllowedFileExtensions` to filter valid files.

Update `TaskApplicator.apply` and `locateFilePathSmart` to accept `ProjectConfigSnapshot configSnapshot` instead of `scopeFolderPaths`. Use `configSnapshot.activeFolderAbsPaths` for scope boundaries.

Refactor `PlanHostScopeGuard.filterPlanTasks` and `inspectTargetPath` to accept `ProjectConfigSnapshot configSnapshot` instead of `projectRoot` and `scopeFolderPaths`. Remove `_resolvePolicy` entirely and directly use `configSnapshot.folderPolicies` to determine absolute paths and allowed extensions for filtering.

Update `JobPathResolver` constructor to accept `ProjectConfigSnapshot configSnapshot` instead of `projectRoot` and `scopeFolderPaths`. Use it to evaluate absolute bounds and search paths.

Update `AiDataSource` interface: change `continueCode`, `planImplementation`, and `reviewImplementation` to accept `required ProjectConfigSnapshot configSnapshot` instead of `scopeFolderPaths`. Remove `scopeFolderPaths` parameters entirely.

In `GeminiDataSource`, implement the updated `AiDataSource` methods by utilizing `configSnapshot.folderPolicies` for paths and extensions. Remove `_resolvePromptScopes` entirely, simplifying scope building to directly consume the snapshot.

In `OpenAiDataSource`, implement the updated `AiDataSource` methods by utilizing `configSnapshot.folderPolicies` for paths and extensions. Remove `_resolvePromptScopes` entirely, simplifying scope building to directly consume the snapshot.

Update `AssistantWorkflowService`: `startPlanWorkflow` and `askGenericAssistantWithParams` must fetch `ProjectConfigSnapshot` via `resolveActiveConfigSnapshot` at the very start. Pass it to `startJob` and `ProjectSnapshotBuilder`. Add an `onAutoWarn` callback to `startPlanWorkflow` and `askGenericAssistantWithParams`, which pauses to show the dialog if `autoWarn` is true. If it returns false, abort.

Update `WorkflowOrchestrator` methods `runAutoPlanCycle` and `resumeFromJob` to use `planJob.configSnapshot` exclusively instead of refreshing the config. Add an `onAutoWarn` callback to `runAutoPlanCycle` to pause before the `update` and `review` steps when `planJob.autoWarnEnabled` is true, aborting the cycle if it returns false.

In `ProjectConfigEditorPage`, add a `DropdownButtonFormField` at the top of the body to select the active config from `_availableConfigs`. Add a button to create a new config calling `createNamedConfigFromDefault`. Display the active config name at the top. Replace the `coreProjectFolderName` dropdown and custom text field with a single `TextField` (`_coreFoldersController`) for a comma-separated list of folders. Save it by splitting by comma.

Create `lib/modules/code_assistant_page/widgets/auto_warn_dialog.dart` containing a `StatelessWidget` called `AutoWarnDialog`. It must accept `ProjectConfigSnapshot` and `List<ProjectFile>` and display the config name, active folder relative paths, allowed extensions, and a list of all attached file paths. It returns a boolean via `Navigator.pop(true/false)`.

In `AiCodeAssistantPage`, replace the `ProjectPickerButton` app bar icon with a label-based button showing the truncated active config name (max 6 chars) and config icon using `ProjectConfigProvider.activeConfigStateNotifier` and `getActiveConfigNameForRoot`. Remove `_pickedFolderPaths` and the 'Pick Scope Folder' UI completely. Add a `_autoWarn` checkbox next to `always auto-run`. Implement a handler to show `AutoWarnDialog` and pass it to `startPlanWorkflow` and `askGenericAssistantWithParams`. Resolve config snapshots manually for image creation and marketing assistant to pass to `startJob`.

In `ConversationViewModal`, remove `_pickedFolderPaths`, the 'Scope Folder' picker button, and `displayCoreFolder`. Rely purely on the config-driven mechanisms implemented via `askGenericAssistantWithParams`.