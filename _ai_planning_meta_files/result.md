### Code Review Report

**1. The ProjectConfigEditorPage supports editing `coreProjectFolderNames` as a list of strings, allowing addition/removal and nested folder paths with slashes.**
*   **Verdict**: **Fully met**
*   *Details*: `ProjectConfigEditorPage` dynamically lists text fields from `_coreFolderControllers`, allowing users to add/remove entries. `_validateCoreFolderName` correctly ensures paths are relative without absolute or repeated slashes but permits standard nested folders.

**2. Saving a named configuration from the Config Editor writes directly to that named configuration file (e.g., `.ai_shaper_frontend.json`) using `_selectedSource?.filePath`, rather than overwriting `.ai_shaper.json`.**
*   **Verdict**: **Fully met**
*   *Details*: In `ProjectConfigEditorPage._saveRootConfig`, the payload is written directly to `_selectedSource?.filePath ?? '${widget.projectRootPath}/.ai_shaper.json'`.

**3. ProjectConfigSnapshot is passed into AiCodeJobManager's `startJob` and `rerunJob` methods, and is durably stored on the instantiated GenerationJob.**
*   **Verdict**: **Fully met**
*   *Details*: `startJob` and `rerunJob` accept `ProjectConfigSnapshot? configSnapshot` and set it on the instantiated `GenerationJob` objects durably.

**4. GlobalJobStarter manages a registry of ProjectConfigSnapshots per group (`_groupSnapshotsById`) instead of a string list, and correctly removes the snapshot when a group is cancelled.**
*   **Verdict**: **Not met**
*   *Details*: `GlobalJobStarter` still manages `_groupScopesById` as a `Map<String, List<String>>`. Needs to be upgraded to hold `ProjectConfigSnapshot` objects. *(Skipped this iteration to manage scope size)*.

**5. AiDataSource methods (continueCode, planImplementation, reviewImplementation) accept an optional ProjectConfigSnapshot, which is utilized by both OpenAiDataSource and GeminiDataSource for scope resolution.**
*   **Verdict**: **Not met**
*   *Details*: The data source methods currently still accept `List<String>? scopeFolderPaths`. *(Skipped this iteration to manage scope size)*.

**6. OpenAiDataSource and GeminiDataSource do not contain try-catch fallback logic to `scopeFolderPath: null` during prompt scope resolution, and throw a ProjectConfigException if the scopes list is empty instead of returning 'lib'.**
*   **Verdict**: **Not met**
*   *Details*: Both data sources still utilize legacy fallback logic in `_resolvePromptScopes`. *(Skipped this iteration to manage scope size)*.

**7. AiCodeAssistantPage has no remaining variables, methods, or calls related to the legacy override core folder UI (e.g., `_displayCoreFolder`, `_resolveGenericScopeFolder`, `setOverrideCoreProjectFolder`).**
*   **Verdict**: **Not met**
*   *Details*: `AiCodeAssistantPage` contains legacy leftovers such as `_displayCoreFolder`, `_resolveGenericScopeFolder`, and calls to `setOverrideCoreProjectFolder`.

**8. AssistantWorkflowService.savePlan strictly validates the provided target path against the active config snapshot's folder policies and allowed file extensions, throwing an exception if the file violates either.**
*   **Verdict**: **Not met**
*   *Details*: `AssistantWorkflowService.savePlan` only checks if the file exists, without any snapshot-based constraint validation.

**9. WorkflowOrchestrator.runAutoPlanCycle restricts MarkerCommentCleaner.cleanProject strictly to the snapshot's active folder paths.**
*   **Verdict**: **Not met**
*   *Details*: It currently passes `workflowScopeFolderPaths` to the cleaner rather than strictly falling back to `snapshot.activeFolderAbsPaths`.

**10. When the autoWarn dialog is cancelled by the user in WorkflowOrchestrator, GlobalJobStarter.instance.markGroupCancelled is explicitly called before terminating the loop.**
*   **Verdict**: **Fully met**
*   *Details*: Validated in `WorkflowOrchestrator.runAutoPlanCycle`. Cancellation prompts cleanly invoke `GlobalJobStarter.instance.markGroupCancelled`.

---
*Note: Addressed the first layer of Not-Met criteria with 3 contained tasks to manage iteration diff limits. Remaining criteria will be tackled in the next iteration.*