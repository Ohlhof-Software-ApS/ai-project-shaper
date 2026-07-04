# Applied tasks report

- Applied tasks: 4
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/widgets/conversation_view_modal.dart
  - Remove the `_pickedFolderPaths` variable completely. Remove the 'Scope Folder' `EditorFilePickerButton` and the associated Wrap/Chip widgets that display the picked paths. In `_handleAsk`, pass `null` for `scopeFolderPaths`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - In both `OpenAiDataSource` and `GeminiDataSource`, update `_resolvePromptScopes`. When `rawScopes` is empty, use `ProjectConfigProvider.getCoreProjectFolderPaths(projectRoot)` and `addAll` to `rawScopes` instead of using the singular fallback. Apply the same correction in `AiCodeJobManager._run` for the empty `scopeFolderPaths` fallback.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Update `WorkflowOrchestrator.runAutoPlanCycle` to accept `bool autoWarn` and `Future<bool> Function(String)? onAutoWarnRequest`. Propagate these parameters from `GlobalJobStarter.runPlanWorkflowAuto` and `AssistantWorkflowService`. Before initiating `JobType.update` and `JobType.review` jobs inside the loop, check if `autoWarn` is true. If so, build the debug warning string (config name, folders, extensions, file paths) and await `onAutoWarnRequest`. If it returns false, terminate the cycle (`terminatedByCancellation = true`).
  - Make orchestrations immune to mid-run config changes. 1) Update `ProjectSnapshotBuilder.buildStructuredCoreSnapshot` to accept a `ProjectConfigSnapshot? snapshot` parameter and pass it to `ProjectConfigProvider.isAllowedExtension`. 2) In `WorkflowOrchestrator.runAutoPlanCycle` and `resumeFromJob`, capture the snapshot once via `ProjectConfigProvider.resolveActiveConfigSnapshot` at the start. 3) Remove all calls to `_refreshScopedConfig`. 4) Pass the captured `snapshot` to `buildStructuredCoreSnapshot` and `ProjectConfigProvider.getAdditionalAiInstructions`. 5) Also capture and pass the snapshot in `AssistantWorkflowService.startPlanWorkflow`.

