# Applied tasks report

- Applied tasks: 1
- Created files: 0

## Details by file
- lib/modules/editor_browser/presentation/bloc/editor_browser_bloc.dart
  - Modify `EditorBrowserBloc.loadChildren` method in `lib/modules/editor_browser/presentation/bloc/editor_browser_bloc.dart` to inject a custom `FsNode` named `_screenshot` with `isDirectory: true` and `path: kScreenshotFolderPath` into the list of nodes whenever the `directoryPath` matches the current project root (`_state.rootPath`). Ensure the list is re-sorted so the new folder appears in the correct order (directories first, then alphabetical).
