Refactor `ProjectConfig` and `ProjectConfigProvider` to enforce strict list-based core folders and remove silent fallbacks.
1. In `ProjectConfig.fromJson()`, if the parsed `folders` list is empty, keep it empty (do NOT add a fallback 'lib').
2. In `ProjectConfigProvider.resolveActiveConfigSnapshot()`, if `rootConfig.coreProjectFolderNames` is empty, throw a `ProjectConfigException('Config folder list is not readable or empty. No silent graceful default fallbacks. Job failed.')`.
3. Remove the methods `getCoreProjectFolderPath()`, `getCurrentScopeFolderPath()`, and `setOverrideCoreProjectFolder()` completely, as they are no longer the source of truth.

Update `ProjectConfigEditorPage` UI to support multiple configs and lists of folders.
1. Replace the single `_selectedCoreFolderOption` and `_customCoreFolderController` with a dynamic list of `TextEditingController`s so the user can add, edit, and remove multiple folder paths in `coreProjectFolderNames`.
2. At the top of the UI, display the full `_resolved?.configName`.
3. Add a Dropdown menu at the top to select and load an active config from `ProjectConfigProvider.listAvailableConfigs` (use `setActiveConfigForRoot` to switch).
4. Add an 'Add Config' button that prompts for a new name, calls `ProjectConfigProvider.createNamedConfigFromDefault()`, and reloads the editor with the new config active.

Update `AiCodeAssistantPage` UI to remove scope picking and implement the auto-warn UI.
1. Remove the `_pickedFolderPaths` list and all UI elements related to picking a scope folder (the `EditorFilePickerButton`s and the `Wrap` displaying selected folders).
2. Add a `bool _autoWarn = false;` state. Add a Checkbox for 'auto-warn' next to the 'always auto-run' checkbox.
3. Fetch the active config name in `initState` and whenever the config editor returns. Replace the `IconButton(Icons.tune)` in the AppBar with a `TextButton.icon` that displays the truncated config name (max 6 chars + '...').
4. Update calls to `AssistantWorkflowService.instance.startPlanWorkflow` and `askGenericAssistantWithParams` to pass an `onAutoWarn` callback that shows the `ProjectSnapshotWarningModal` (if `_autoWarn` is true). Remove any arguments passing `scopeFolderPaths`.

Update `ConversationViewModal` UI to remove scope picking.
1. Remove the `_pickedFolderPaths` list and all UI elements related to picking a scope folder (the `EditorFilePickerButton`, the `Wrap` displaying selected folders, etc.).
2. Update `_handleAsk` to no longer pass `scopeFolderPaths` to the `onAskAssistant` callback.

Create the `ProjectSnapshotWarningModal` for the auto-warn feature.
1. Create a new stateless widget file: `ProjectSnapshotWarningModal`.
2. Implement a `static Future<bool> show(BuildContext context, ProjectConfigSnapshot snapshot, List<ProjectFile> files)` method.
3. The dialog content must display:
   - Config Name: `snapshot.configName`
   - Active Core Folders: `snapshot.activeFolderRelPaths.join(', ')`
   - Allowed Extensions: `snapshot.unionAllowedExtensions.join(', ')`
   - An expanded scrollable list showing the `filePath` of every file in `files`.
4. Add actions for 'Cancel' (returns false) and 'Continue' (returns true).

Update `GlobalJobStarter` and `AiCodeJobManager` to use `ProjectConfigSnapshot` for orchestration immutability.
1. In `GlobalJobStarter`, replace `_groupScopesById` with `final Map<String, ProjectConfigSnapshot> _groupConfigById = {};`.
2. Replace `registerGroupScopes`, `getGroupScopes`, and `clearGroupScopes` with `registerGroupConfig(String groupId, ProjectConfigSnapshot config)`, `ProjectConfigSnapshot? getGroupConfig(String? groupId)`, and `clearGroupConfig(String? groupId)`.
3. In `AiCodeJobManager._run()`, when resolving `scopeFolderPaths` for saving and bounds, use `GlobalJobStarter.instance.getGroupConfig(groupId)?.activeFolderAbsPaths`. If null, call `ProjectConfigProvider.resolveActiveConfigSnapshot` to fetch the active paths.

Wire `AssistantWorkflowService` and `WorkflowOrchestrator` to use the Config Snapshots and Auto-Warn.
1. In `AssistantWorkflowService.startPlanWorkflow` and `askGenericAssistantWithParams`, remove the `scopeFolderPaths` and `applyOverrideSelection` parameters. Add a `Future<bool> Function(ProjectConfigSnapshot, List<ProjectFile>)? onAutoWarn` parameter.
2. Fetch `ProjectConfigSnapshot configSnapshot = await ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath);` and use `configSnapshot.activeFolderAbsPaths` for building the project files.
3. If `onAutoWarn` is provided, invoke it with the snapshot and files. If it returns false, abort the workflow.
4. Call `GlobalJobStarter.instance.registerGroupConfig(job.id, configSnapshot)`.
5. In `WorkflowOrchestrator.runAutoPlanCycle`, add the `onAutoWarn` callback parameter. Fetch the snapshot using `GlobalJobStarter.instance.getGroupConfig(groupId)` and use its `activeFolderAbsPaths` for scoping. Invoke `onAutoWarn(configSnapshot, updatedProjectFileList)` before starting the `updateJob`, aborting if it returns false.