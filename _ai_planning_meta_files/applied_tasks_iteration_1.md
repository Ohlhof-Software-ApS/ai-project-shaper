# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/project_snapshot_builder.dart
  - Implement `buildTestFolderSnapshot` in `ProjectSnapshotBuilder`. It should scan `test` and `integration_test` folders for `.dart` files, read their content, clean file path comments using `FilePathCommentLineCleaner`, and append them to a buffer with the file name header. It should take an optional `rootPath` argument defaulting to `currentGlobalEditorRootPath`. Also remove the `//PLAN` comment.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Replace the local `_buildTestFolderSnapshot` method with `ProjectSnapshotBuilder.buildTestFolderSnapshot` in `QaWorkflowOrchestrator`. Update `_runImprovementLoop` to use the new static method. Ensure imports are updated.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Update the "Ask Generic Assistant" button callback. When `_grantProjectAccess` is true, generate snapshots for: 1) Core project (`ProjectSnapshotBuilder.buildWholeCoreProjectFolderSnapshot`), 2) Tests (`ProjectSnapshotBuilder.buildTestFolderSnapshot`), and 3) Assets (`ProjectSnapshotBuilder.buildAssetListSnapshot`). Combine all three into the prompt text sent to the AI.
