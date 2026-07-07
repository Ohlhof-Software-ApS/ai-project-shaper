# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Clean up legacy UI state and methods: - Remove `_displayCoreFolder` and `_updateDisplayCoreFolder()` entirely. - Remove `_resolveGenericScopeFolder()` and `_prepareGenericScopeAndRefresh()` entirely. - Remove the `ProjectConfigProvider.setOverrideCoreProjectFolder` call from the `ProjectPickerButton`'s `onProjectSelected` callback. - In `_openProjectConfigEditor()`, remove the scope-setting logic and just show a success snackbar after `ProjectConfigEditorPage.show` returns true. - In the 'Create Image(s)' button `onPressed`, remove the call to `_prepareGenericScopeAndRefresh`. - In `_savePlan()`, update the call to `AssistantWorkflowService.instance.savePlan` to pass `currentGlobalEditorRootPath` as `rootPath`.
- lib/modules/code_assistant_page/services/assistant_workflow_service.dart
  - Strictly validate the target path in `savePlan`: - Update the `savePlan` signature to accept `required String rootPath`. - Resolve the active `ProjectConfigSnapshot` using `ProjectConfigProvider.resolveActiveConfigSnapshot(rootPath)`. - Use `snapshot.matchingFolderPolicyForAbsolutePath(targetPath)` to find the folder policy. If it returns null, throw an `Exception` stating the path is outside active folder policies. - Check if the file extension of `targetPath` is contained in the matched policy's `effectiveAllowedFileExtensions`. If not, throw an `Exception` stating the file extension is not allowed.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Restrict MarkerCommentCleaner in auto-plan cycle: - In `runAutoPlanCycle`, locate the `MarkerCommentCleaner.cleanProject` call (which executes before the review job). - Change the `scopeFolderPaths` argument to strictly pass `snapshot.activeFolderAbsPaths` instead of `workflowScopeFolderPaths`. This ensures cleanup is strictly limited to the active config's folders.

