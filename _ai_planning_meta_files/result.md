### Git Workflow & Tool Improvements

I have addressed the plan to streamline the git workflow and improve the Git Tool's usability and aesthetics.

**1. Simplified Branch Creation**
- **Removed Dialog**: The "Name branch" dialog has been removed. The "Plan implementation" flow now automatically generates a branch name using the `ai/YYYYMMDD...` timestamp format immediately.

**2. Git Tool Layout & Theming**
- **Optimized Columns**: The branch list is now a fixed-width sidebar (240px), giving significantly more space to the commit history and file diff views.
- **Unified Theme**: The `DiffView` no longer uses a hardcoded black background. It now adapts to the application theme (using surface colors), making it consistent with the rest of the bright UI.

**3. Enhanced Commit Visualization**
- **Merge Highlighting**: Merge commits (commits with multiple parents) are now visually distinct in the `CommitListView`. They feature a specific merge icon and a subtle background color highlight to stand out from regular commits.
- **Better Diff for Merges**: When selecting a merge commit, the tool now calculates the diff against the *first parent* (the target branch). This effectively shows the "total delta" introduced by the merged feature branch, listing all files changed or added by that merge, rather than an empty or combined diff.