# Applied tasks report

- Applied tasks: 6
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In `lib/modules/code_assistant_page/code_assistant_page.dart`, remove the `_promptBranchName` method. In the `onFilesPicked` callback for the 'Plan implementation' button, remove the call to `_promptBranchName` and instead pass `null` to `_sanitizeAiBranchName` to generate a timestamp-based branch name automatically.
- lib/modules/git/ui/git_tool_page.dart
  - In `lib/modules/git/ui/git_tool_page.dart`, modify the main `Row` layout. Change the first child (Branch list) from `Expanded(flex: 1)` to a `SizedBox` with a fixed width of 240 pixels. Increase the flex values of the Commit list and Diff view to utilize the remaining space effectively.
- lib/modules/git/data/git_service.dart
  - In `lib/modules/git/ui/git_tool_page.dart`, update the `_onCommitSelected` method to check if the selected commit is a merge (has more than 1 parent). Pass this boolean as a named argument `isMerge` to the `_service.getDiffSummary` call.
- lib/modules/git/ui/widgets/commit_list_view.dart
  - In `lib/modules/git/data/git_service.dart`, update the `getDiffSummary` method signature to accept an optional named parameter `{bool isMerge = false}`. Inside the method, if `isMerge` is true, execute `git diff --name-status <commitHash>^1 <commitHash>` to get the delta against the first parent. If false, retain the existing `git show` logic.
- lib/modules/git/ui/widgets/diff_view.dart
  - In `lib/modules/git/ui/widgets/commit_list_view.dart`, update the `_buildCommitItem` (or `itemBuilder`) logic. Identify merge commits by checking `commit.parentHashes.length > 1`. For merge commits, use `Icons.call_merge` as the leading icon (or secondary indication) and apply a subtle background color (e.g., `Theme.of(context).colorScheme.surfaceContainerHigh`) to the `ListTile` to highlight them.
- lib/main.dart
  - In `lib/modules/git/ui/widgets/diff_view.dart`, remove the hardcoded `Colors.black87` background and `Colors.white` text color. Instead, use `Theme.of(context).colorScheme.surfaceContainerLow` (or similar) for the container background and `Theme.of(context).textTheme.bodyMedium` (monospace) for the text to match the app's light/thematic style.
