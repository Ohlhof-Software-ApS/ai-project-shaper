# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/git/data/git_service.dart
  - Add a method `Future<void> createBranchFromCommit(String workingDirectory, String name, String commitHash)` to `GitService`. This method should execute `git checkout -b <name> <commitHash>`.
- lib/modules/git/ui/widgets/commit_list_view.dart
  - Update `CommitListView` to include a callback `final Function(GitCommit commit) onCreateBranch;`. In the `itemBuilder`, add a trailing `IconButton` (icon: `Icons.call_split`) or a `PopupMenuButton` to the `ListTile` that triggers this callback for the specific commit.
- lib/modules/git/ui/git_tool_page.dart
  - In `GitToolPage`, update the instantiation of `CommitListView` to provide the `onCreateBranch` callback. Implement the callback to: 1. Show a dialog asking the user for a new branch name. 2. If confirmed, call `_service.createBranchFromCommit` with the selected commit's hash. 3. Handle errors and refresh the view upon success.
