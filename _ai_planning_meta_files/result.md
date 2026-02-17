I have addressed the plan to unify the test folder snapshot creation and enhance the Generic Assistant's context.

### Changes
1.  **`ProjectSnapshotBuilder`**: Added a new static method `buildTestFolderSnapshot`. This method iterates through `test` and `integration_test` directories, collects `.dart` files, and formats them into a single string snapshot, similar to how the core project snapshot is built. I also applied the `FilePathCommentLineCleaner` to ensure clean output.
2.  **`QaWorkflowOrchestrator`**: Removed the local `_buildTestFolderSnapshot` method and replaced it with calls to `ProjectSnapshotBuilder.buildTestFolderSnapshot` to centralize this logic.
3.  **`AiCodeAssistantPage`**: Updated the "Ask Generic Assistant" button's action. When "Grant access to project" is checked, it now gathers snapshots for:
    *   Core Project Code (`lib`)
    *   Tests (`test`, `integration_test`)
    *   Assets List
    These are all appended to the prompt to provide the AI with a comprehensive view of the project state.