# Acceptance Criteria Review

## 1. Clicking 'Plan implementation' immediately creates a new branch named `ai/<timestamp>` without showing a dialog asking for a name.
**Not Met.**
The current implementation in `lib/modules/code_assistant_page/code_assistant_page.dart` calls `_promptBranchName()` inside the `onFilesPicked` callback. This displays a dialog asking for a branch suffix. To meet the criteria, this call must be removed and `_sanitizeAiBranchName(null)` should be called directly to generate the timestamp-based name automatically.

## 2. The Git Tool page layout shows the branch list in a narrow fixed-width column on the left, leaving the majority of the screen width for the commit log and diff viewer.
**Not Met.**
In `lib/modules/git/ui/git_tool_page.dart`, the branch list is wrapped in `Expanded(flex: 1, ...)`. This divides the screen proportionally (1:2:2). To meet the criteria, the branch list should be wrapped in a `SizedBox` with a fixed width (e.g., 240px) so it doesn't grow with the window size, reserving more space for the other columns.

## 3. In the Git Tool commit list, merge commits are visually distinguishable from normal commits (e.g., via background color or icon).
**Not Met.**
The `CommitListView` in `lib/modules/git/ui/widgets/commit_list_view.dart` renders all commits uniformly using a standard `ListTile`. It does not check for multiple parents or apply specific styling/icons for merge commits.

## 4. Selecting a merge commit in the Git Tool displays a list of files that were changed in that merge relative to the branch it was merged into (the first parent).
**Not Met.**
The `GitToolPage` calls `_service.getDiffSummary` with just the commit hash. `GitService` implements this using `git show --name-status`. For merge commits, `git show` typically produces a combined diff or nothing (unless conflicts occurred), rather than the full set of changes introduced by the merge relative to the first parent. Logic is needed to detect merge commits and use `git diff <parent1> <commit>` instead.

## 5. The file diff viewer in the Git Tool uses the app's current theme colors (light background in light mode) instead of a hardcoded dark terminal style.
**Not Met.**
In `lib/modules/git/ui/widgets/diff_view.dart`, the container background is hardcoded to `Colors.black87` and the text color to `Colors.white`. This ignores the app's theme and does not match the acceptance criteria.