### Code Review Report

**1. The ProjectConfigEditorPage supports editing `coreProjectFolderNames` as a list of strings, allowing addition/removal and nested folder paths with slashes.**
- **Verdict**: Met. The `_buildRootEditor` section manages a list of `_coreFolderControllers` correctly and `_validateCoreFolderName` allows nested folder paths with slashes.

**2. Saving a named configuration from the Config Editor writes directly to that named configuration file (e.g., `.ai_shaper_frontend.json`) using `_selectedSource?.filePath`, rather than overwriting `.ai_shaper.json`.**
- **Verdict**: Met. `_saveRootConfig` safely accesses `_selectedSource?.filePath ?? '${widget.projectRootPath}/.ai_shaper.json'`.

**3. ProjectConfigSnapshot is passed into AiCodeJobManager's `startJob` and `rerunJob` methods, and is durably stored on the instantiated GenerationJob.**
- **Verdict**: Met. `AiCodeJobManager` supports passing and storing `configSnapshot` in `GenerationJob` via `startJob` and `rerunJob`.

**4. GlobalJobStarter manages a registry of ProjectConfigSnapshots per group (`_groupSnapshotsById`) instead of a string list, and correctly removes the snapshot when a group is cancelled.**
- **Verdict**: Not Met. `GlobalJobStarter` still relies on `final Map<String, List<String>> _groupScopesById = <String, List<String>>{};` to store group scopes.

**5. AiDataSource methods (continueCode, planImplementation, reviewImplementation) accept an optional ProjectConfigSnapshot, which is utilized by both OpenAiDataSource and GeminiDataSource for scope resolution.**
- **Verdict**: Not Met. The `AiDataSource` interface and its implementations still accept `List<String>? scopeFolderPaths` instead of a `ProjectConfigSnapshot`.

**6. OpenAiDataSource and GeminiDataSource do not contain try-catch fallback logic to `scopeFolderPath: null` during prompt scope resolution, and throw a ProjectConfigException if the scopes list is empty instead of returning 'lib'.**
- **Verdict**: Partially Met. While there's no try-catch fallback, they still resolve fallback strings by checking if the passed `scopeFolderPaths` list is empty, falling back to reading from `ProjectConfigProvider`. This must be updated to strictly throw if `configSnapshot` is missing or empty.

**7. AiCodeAssistantPage has no remaining variables, methods, or calls related to the legacy override core folder UI (e.g., `_displayCoreFolder`, `_resolveGenericScopeFolder`, `setOverrideCoreProjectFolder`).**
- **Verdict**: Met. The legacy override core folder UI variables and calls have been completely removed.

**8. AssistantWorkflowService.savePlan strictly validates the provided target path against the active config snapshot's folder policies and allowed file extensions, throwing an exception if the file violates either.**
- **Verdict**: Met. `AssistantWorkflowService.savePlan` calls `matchingFolderPolicyForAbsolutePath` and throws appropriately if criteria are violated.

**9. WorkflowOrchestrator.runAutoPlanCycle restricts MarkerCommentCleaner.cleanProject strictly to the snapshot's active folder paths.**
- **Verdict**: Met. Handled via `scopeFolderPaths: snapshot.activeFolderAbsPaths` inside `runAutoPlanCycle`.

**10. When the autoWarn dialog is cancelled by the user in WorkflowOrchestrator, GlobalJobStarter.instance.markGroupCancelled is explicitly called before terminating the loop.**
- **Verdict**: Met. `markGroupCancelled` is explicitly invoked before breaking the loop on `autoWarn` rejection.

---
**Summary**: Most structural ACs are satisfied, but `GlobalJobStarter` and `AiDataSource` still depend on string arrays instead of `ProjectConfigSnapshot` instances for tracking group policies and prompt generation contexts. 3 tasks have been formulated to wrap this up.