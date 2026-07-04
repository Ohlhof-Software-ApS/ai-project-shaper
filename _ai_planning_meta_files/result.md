# Code Review Report

**1. The 'pick scope folder' feature is completely removed from the UI (no buttons, no chips) and the `_pickedFolderPaths` variable is removed from `code_assistant_page.dart`.**
*Partially Met:* Removed successfully from `code_assistant_page.dart`, but the variable and UI controls (buttons, chips) still exist in `lib/modules/code_assistant_page/widgets/conversation_view_modal.dart`.

**2. `ProjectConfigProvider` exposes a list of folders via `getCoreProjectFolderPaths`.**
*Met:* `getCoreProjectFolderPaths` is implemented and exposes a list.

**3. `ProjectConfigEditorPage` contains a dropdown to switch the active configuration.**
*Met:* The dropdown is correctly implemented using `listAvailableConfigs`.

**4. `ProjectConfigEditorPage` contains a button to create a new configuration by prompting for a name and copying the default config.**
*Met:* Implemented accurately.

**5. The full active config name is prominently visible at the top of the `ProjectConfigEditorPage`.**
*Met:* The name is displayed prominently.

**6. The project config edit button in `AiCodeAssistantPage`'s AppBar shows the active config name truncated to a maximum of 6 characters + '...'.**
*Met:* Implemented as requested.

**7. An 'auto-warn' checkbox is present next to the 'always auto-run' checkbox in `AiCodeAssistantPage`.**
*Met:* Checkbox is present.

**8. When 'auto-warn' is true, starting a plan or code-attached generic assistant job triggers a warning modal displaying the config name, active folders, allowed extensions, and file paths. If cancelled, the job does not start.**
*Met:* Warning modal correctly interrupts the start flow.

**9. Invalid or missing configurations actively throw a `ProjectConfigException` instead of falling back silently.**
*Met:* Exceptions are actively thrown during config resolution.

**10. Data sources (OpenAI, Gemini), `TaskApplicator`, and `WorkflowOrchestrator` rely strictly on the multiple core folders list instead of a single scope.**
*Partially Met:* The data sources (`GeminiDataSource`, `OpenAiDataSource`) and `AiCodeJobManager` still fall back to `ProjectConfigProvider.getCoreProjectFolderPath` (singular) when scope lists are empty, instead of using the new plural method.

**11. `WorkflowOrchestrator` uses the `autoWarn` check before initiating Update and Review jobs.**
*Not Met:* The orchestrator loops ignore the `autoWarn` state entirely and immediately proceed to start `Update` and `Review` jobs without the modal interrupt.

**12. `WorkflowOrchestrator` and `AssistantWorkflowService` capture the config snapshot and pass it down so running orchestrations are unaffected by later config changes.**
*Not Met:* The orchestrator frequently calls `_refreshScopedConfig` inside the loops and fetches instructions freshly, which leaves it vulnerable to mid-run config changes.