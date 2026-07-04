### Code Review Report

All acceptance criteria have been fully met.

- **'pick scope folder' removed:** The `_pickedFolderPaths` variable and the associated UI buttons/chips have been successfully removed from `AiCodeAssistantPage`.
- **`ProjectConfigProvider` exposes list of folders:** `getCoreProjectFolderPaths` has been implemented and correctly returns the core folders.
- **`ProjectConfigEditorPage` dropdown:** A dropdown correctly enables switching the active configuration.
- **New configuration creation:** A button prompts for a name, duplicates the default config, and activates the new config.
- **Active config name visibility:** Prominently displayed in `ProjectConfigEditorPage` (headline text) and the AppBar button of `AiCodeAssistantPage` (truncated to 6 chars max with `...`).
- **Auto-warn Checkbox & Modal:** The checkbox is successfully positioned next to the 'always auto-run' checkbox. When starting a generic assistant or plan job, a modal debug string is correctly triggered including config name, core folders, allowed extensions, and file paths. Flow execution halts if cancelled.
- **Explicit `ProjectConfigException`:** The provider actively throws rather than defaulting silently on missing or invalid configurations.
- **Multiple core folders logic:** Data sources, `TaskApplicator`, and `WorkflowOrchestrator` signatures now strictly rely on a list of `scopeFolderPaths` instead of a singular scope string.
- **Update & Review Auto-warn:** `WorkflowOrchestrator` properly uses `autoWarn` right before generating update and review jobs in the loop.
- **Snapshot passing:** `ProjectConfigSnapshot` is correctly resolved prior to orchestration run loops and passed down to `ProjectSnapshotBuilder` and `getAdditionalAiInstructions`, locking the policy config for the duration of the orchestrated stages.

Great job on comprehensively completing these sweeping architectural changes!