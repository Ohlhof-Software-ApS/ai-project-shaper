### Implementation Plan

1.  **Remove "Pick Scope Folder" Feature & Enforce Config-Based Scope:**
    We will strip out all UI components for `_pickedFolderPaths` in `AiCodeAssistantPage` and `ConversationViewModal`. We will also remove `GlobalJobStarter`'s scope registry (`registerGroupScopes`), since the scope is now statically bound to the job via `ProjectConfigSnapshot`.

2.  **Make `coreProjectFolderNames` a Strict List:**
    `ProjectConfig` will manage `coreProjectFolderNames` as a `List<String>`. Any remaining fallbacks to `'lib'` will be removed. If the configuration provides no folders, `ProjectConfigProvider.resolveActiveConfigSnapshot` will throw an exception, immediately halting job creation without silent fallbacks.

3.  **Capture Config Snapshot at Job Start:**
    `GenerationJob` will require `ProjectConfigSnapshot` at instantiation. Every sub-job and orchestration step (update, apply, review) will pass this identical snapshot down. This guarantees orchestrations are immune to real-time changes in the project config or project selections.

4.  **Auto-Warn Feature:**
    An `auto-warn` checkbox will be added to the UI next to `always auto-run`. A new `AutoWarnDialog` will be implemented to intercept orchestration requests and code-attached generic prompts. The dialog will display the `configName`, active folders, allowed extensions, and a list of all attached files. The user can proceed or cancel.

5.  **Project Config Editor Enhancements:**
    The active config will be visible as a truncated text button in the `AiCodeAssistantPage` app bar. The `ProjectConfigEditorPage` will be upgraded with a dropdown to switch between available `.ai_shaper_*.json` configs and a button to create new configs by cloning the default config. The editor for `coreProjectFolderName` will be replaced with a single `TextField` accepting comma-separated folder paths (e.g. `lib/module_1, test`), seamlessly supporting nested directories.

6.  **Refactor Subsystems to Consume `ProjectConfigSnapshot`:**
    `ProjectSnapshotBuilder`, `TaskApplicator`, `PlanHostScopeGuard`, and all AI Data Sources (`GeminiDataSource`, `OpenAiDataSource`) will be updated to accept `ProjectConfigSnapshot` as their primary source of truth, removing all redundant configuration lookups.