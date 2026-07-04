1. Remove the `_pickedFolderPaths` list and any UI related to picking scope folders (e.g., the 'Pick Scope Folder' button, '+ Folder' button, and the Wrap displaying the chips).
2. Remove the `scopeFolderPaths` argument from `askGenericAssistantWithParams` and `startPlanWorkflow` calls in this file.
3. Add a boolean `_autoWarn` state (default false). Add a Checkbox for it next to the 'always auto-run' checkbox.
4. Change the `IconButton` for 'Project Config' in the AppBar to a `ValueListenableBuilder<int>` listening to `ProjectConfigProvider.activeConfigStateNotifier`. Inside it, use a `FutureBuilder<String>` calling `ProjectConfigProvider.getActiveConfigNameForRoot(currentGlobalEditorRootPath)` to render a label-based button (like `TextButton.icon`). The label should show the config name, truncated to a maximum of 6 characters followed by '...', and use `Icons.tune`.
5. Define an `_onAutoWarnRequest` callback method that takes a `String` (debug info) and shows an `AlertDialog` with a scrollable `Text` area for the debug info, and returns a `Future<bool>` (true for Continue, false for Cancel). Pass `_autoWarn` and this callback to `startPlanWorkflow` and `askGenericAssistantWithParams`.

1. Add `static Future<List<String>> getCoreProjectFolderPaths(String projectRoot)` which returns a list of absolute paths derived from `(await resolveActiveConfigSnapshot(projectRoot)).folderPolicies.map((p) => p.folderAbsPath).toList()`.
2. Ensure `resolveActiveConfigSnapshot` aggressively throws a `ProjectConfigException` if the config is invalid, missing required fields, or if a configured folder does not exist or is unreadable. Remove any silent fallbacks that might hide these errors, enforcing fail-fast behavior (AC9).

1. Add a new `Card` at the very top of the editor called 'Active Config Selection'.
2. In this card, use `ProjectConfigProvider.listAvailableConfigs` within a `FutureBuilder` to display a `DropdownButtonFormField` of available configurations.
3. When a new config is selected from the dropdown, call `ProjectConfigProvider.setActiveConfigForRoot` and then `_loadConfig()`.
4. Add an `ElevatedButton` 'Create New Config' in the same card. When pressed, open a dialog asking for a config name. Use `ProjectConfigProvider.createNamedConfigFromDefault`, then call `_loadConfig()` to reload the view with the new config.
5. Display the full active config name in a prominent `Text` widget at the top of the editor.

1. Update the `startPlanWorkflow` and `askGenericAssistantWithParams` signatures to accept `required bool autoWarn` and `Future<bool> Function(String)? onAutoWarnRequest`.
2. In `startPlanWorkflow`, replace the reliance on `scopeFolderPaths` with a call to `ProjectConfigProvider.getCoreProjectFolderPaths(root)` to get the scopes.
3. Before starting the Plan job (in `startPlanWorkflow`) and Generic job (in `askGenericAssistantWithParams` when `attachCode` is true), if `autoWarn` is true:
   - Build a debug string containing: the active config name, the list of active core folder paths, allowed file extensions, and the list of file names from `ProjectSnapshotBuilder.buildStructuredCoreSnapshot`.
   - Await `onAutoWarnRequest(debugString)`. If it returns false, abort the method immediately without starting the job.