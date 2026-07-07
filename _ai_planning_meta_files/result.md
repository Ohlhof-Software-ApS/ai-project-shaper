### Review Report

1. **The ProjectConfigEditorPage supports editing `coreProjectFolderNames` as a list of strings, allowing addition/removal and nested folder paths with slashes.**
   - **Verdict:** Met. `_coreFolderControllers` allows managing a dynamic list of strings and `_validateCoreFolderName` accepts nested paths with slashes.
2. **Saving a named configuration from the Config Editor writes directly to that named configuration file (e.g., `.ai_shaper_frontend.json`) using `_selectedSource?.filePath`, rather than overwriting `.ai_shaper.json`.**
   - **Verdict:** Met. Addressed in `_saveRootConfig` using `_selectedSource?.filePath`.
3. **ProjectConfigSnapshot is passed into AiCodeJobManager's `startJob` and `rerunJob` methods, and is durably stored on the instantiated GenerationJob.**
   - **Verdict:** Not met. `startJob` and `rerunJob` do not accept `configSnapshot` as an argument and thus do not pass it to the `GenerationJob` constructor.
4. **GlobalJobStarter manages a registry of ProjectConfigSnapshots per group (`_groupSnapshotsById`) instead of a string list, and correctly removes the snapshot when a group is cancelled.**
   - **Verdict:** Not met. `GlobalJobStarter` still uses `_groupScopesById` mapped to `List<String>` instead of managing actual `ProjectConfigSnapshot`s.
5. **AiDataSource methods (continueCode, planImplementation, reviewImplementation) accept an optional ProjectConfigSnapshot, which is utilized by both OpenAiDataSource and GeminiDataSource for scope resolution.**
   - **Verdict:** Not met. The methods still accept `List<String>? scopeFolderPaths`.
6. **OpenAiDataSource and GeminiDataSource do not contain try-catch fallback logic to `scopeFolderPath: null` during prompt scope resolution, and throw a ProjectConfigException if the scopes list is empty instead of returning 'lib'.**
   - **Verdict:** Not met. The `try-catch` block during scope resolution is still present, and `_scopeFoldersString` still returns `'lib'` if scopes are empty.
7. **AiCodeAssistantPage has no remaining variables, methods, or calls related to the legacy override core folder UI (e.g., `_displayCoreFolder`, `_resolveGenericScopeFolder`, `setOverrideCoreProjectFolder`).**
   - **Verdict:** Not met. These variables and methods still exist in `AiCodeAssistantPage`.
8. **AssistantWorkflowService.savePlan strictly validates the provided target path against the active config snapshot's folder policies and allowed file extensions, throwing an exception if the file violates either.**
   - **Verdict:** Not met. The validation happens loosely in the UI tier, not strictly within the service method itself.
9. **WorkflowOrchestrator.runAutoPlanCycle restricts MarkerCommentCleaner.cleanProject strictly to the snapshot's active folder paths.**
   - **Verdict:** Not met. `MarkerCommentCleaner.cleanProject` is called without passing `scopeFolderPaths`.
10. **When the autoWarn dialog is cancelled by the user in WorkflowOrchestrator, GlobalJobStarter.instance.markGroupCancelled is explicitly called before terminating the loop.**
    - **Verdict:** Not met. The loop breaks when `!proceed` is true, but `GlobalJobStarter.instance.markGroupCancelled` is not explicitly called.

*(Note: To respect context limits, tasks are scoped to criteria 3, 6, 9, and 10 for this iteration. Remaining unmet criteria will be addressed in subsequent iterations.)*