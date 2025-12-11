# Applied tasks report

- Applied tasks: 8
- Created files: 6
  - lib/modules/git/domain/git_models.dart
  - lib/modules/git/data/git_service.dart
  - lib/modules/git/ui/git_tool_page.dart
  - lib/modules/git/ui/widgets/commit_list_view.dart
  - lib/modules/git/ui/widgets/branch_list_view.dart
  - lib/modules/git/ui/widgets/diff_view.dart

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Modify `lib/modules/code_assistant_page/code_assistant_page.dart`: In the `_AiCodeAssistantPageState` class, update the `EditorFilePickerButton`'s `onFilesPicked` callback for the 'Plan implementation' section. Insert logic to detect the primary branch (main/master). Run `git rev-list --count main..dev`. If count > 0, show a `showDialog` (barrierDismissible: false) with options to Merge, Delete, or Cancel. Implement the merge logic (checkout main, merge dev) inside the dialog callback.
- lib/modules/git/domain/git_models.dart
  - Modify `lib/modules/code_assistant_page/code_assistant_page.dart`: Add an `IconButton` in the `AppBar` actions list (e.g., `Icons.git_branch` or `Icons.source`) that navigates to `GitToolPage`.
- lib/modules/git/data/git_service.dart
  - Create `lib/modules/git/domain/git_models.dart`: Define data classes `GitCommit` (hash, author, date, message, parents), `GitBranch` (name, isCurrent, isRemote), and `GitFileDiff` (filePath, diffContent).
- lib/modules/git/ui/git_tool_page.dart
  - Create `lib/modules/git/data/git_service.dart`: Implement `GitService` class using `GitClient`. Add methods: `getBranches()` (parses `git branch -a`), `getCommitHistory()` (parses `git log` with custom format), `getGraphRaw()` (returns `git log --graph` string), `getDiff(String commitHash)` (returns `git show` output parsed into files), `createBranch(String name, String startPoint)`, `checkout(String branch)`.
- lib/modules/git/ui/widgets/commit_list_view.dart
  - Create `lib/modules/git/ui/git_tool_page.dart`: Implement a `StatefulWidget` scaffold. Use a split-view layout (or tabs on smaller screens). Left: Branch List. Center: Commit History. Right: Diff View. Initialize `GitService` and load data on `initState`.
- lib/modules/git/ui/widgets/branch_list_view.dart
  - Create `lib/modules/git/ui/widgets/branch_list_view.dart`: A widget displaying a list of branches. Highlight the current branch. Add tap handlers to checkout branches.
- lib/modules/git/ui/widgets/diff_view.dart
  - Create `lib/modules/git/ui/widgets/commit_list_view.dart`: A widget displaying the list of `GitCommit` objects. Highlight the selected commit. Include a toggle or view to show the raw ASCII graph from `git log --graph`.
- lib/main.dart
  - Create `lib/modules/git/ui/widgets/diff_view.dart`: A widget that takes a `GitCommit` (or diff data). Displays a list of changed files. Clicking a file shows the text diff in a scrollable area.
