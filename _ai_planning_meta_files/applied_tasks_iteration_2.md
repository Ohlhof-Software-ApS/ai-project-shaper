# Applied tasks report

- Applied tasks: 1
- Created files: 0

## Details by file
- lib/modules/editor_browser/presentation/bloc/editor_browser_bloc.dart
  - Update `loadChildren` in `EditorBrowserBloc` to prevent injecting the `_screenshot` folder if `_state.rootPath` is equivalent to `kScreenshotFolderPath`. Normalize both paths (trim, uniform separators) before comparison to ensure robust recursion prevention.
