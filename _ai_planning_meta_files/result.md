I have reviewed the code, specifically `EditorBrowserBloc` and `constants.dart`, against the acceptance criteria.

### Acceptance Criteria Review

1.  **Include folder named `_screenshot` at root**: Fully met. The `EditorBrowserBloc.loadChildren` method checks if the current directory is the root and, if so, attempts to inject a `_screenshot` node.
2.  **Sorted among other folders**: Fully met. After injection, the list of nodes is sorted using a comparator that prioritizes directories and then sorts alphabetically. Since `_screenshot` starts with an underscore, it naturally appears at the top of the folder list.
3.  **Expand and list contents of `kScreenshotFolderPath`**: Fully met. The injected node carries the path defined by `kScreenshotFolderPath`. When the UI expands this node, it triggers `loadChildren` with that path, which subsequently lists the actual contents of the screenshot directory via the file system data source.
4.  **Select file returns absolute path**: Fully met. The children of the screenshot folder are loaded with their absolute paths by the data source. Selection logic stores and returns these absolute paths.
5.  **Only at project root**: Fully met. The injection block is guarded by `if (directoryPath == _state.rootPath)`.
6.  **No recursive injection if root == screenshot path**: Fully met. There is an explicit check `if (rootNorm != screenNorm)` that normalizes separators and prevents injection if the project root matches the screenshot folder path.

The logic is correctly implemented in `EditorBrowserBloc.dart`.