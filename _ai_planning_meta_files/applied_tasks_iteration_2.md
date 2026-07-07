# Applied tasks report

- Applied tasks: 4
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Update `startJob` and `rerunJob` in `AiCodeJobManager` to accept an optional `ProjectConfigSnapshot? configSnapshot` named parameter. Pass this `configSnapshot` directly into the `GenerationJob` constructor call in both methods.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - In `WorkflowOrchestrator.runAutoPlanCycle`: 1) When calling `MarkerCommentCleaner.cleanProject`, pass the `scopeFolderPaths: workflowScopeFolderPaths` parameter to ensure cleanup is restricted to active scopes. 2) There are two places where the `autoWarn` logic handles a user cancellation (`!proceed`). In both places, explicitly call `GlobalJobStarter.instance.markGroupCancelled(groupId, reason: 'autoWarn cancelled');` before setting `terminatedByCancellation = true` and breaking the loop.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - In `OpenAiDataSource`: 1) Modify `_resolvePromptScopes` to remove the try-catch block wrapping `ProjectConfigProvider.getEffectiveResolvedConfig`. Do not provide any fallback to `scopeFolderPath: null`. 2) Update `_scopeFoldersString` to throw a `ProjectConfigException('Empty scopes list is not allowed')` if `scopes.isEmpty` instead of returning `'lib'`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - In `GeminiDataSource`: 1) Modify `_resolvePromptScopes` to remove the try-catch block wrapping `ProjectConfigProvider.getEffectiveResolvedConfig`. Do not provide any fallback to `scopeFolderPath: null`. 2) Update `_scopeFoldersString` to throw a `ProjectConfigException('Empty scopes list is not allowed')` if `scopes.isEmpty` instead of returning `'lib'`.

