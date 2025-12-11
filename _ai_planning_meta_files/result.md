### Git Workflow Improvements

I have planned two major enhancements to the git integration:

1.  **Git Safety Dialog (Plan 1):**
    *   Integrated directly into the "Plan implementation" flow in `AiCodeAssistantPage`.
    *   Before creating the temporary `dev` or feature branch, the system will check if a local `dev` branch already exists and contains commits not present in `main` (or `master`).
    *   If unmerged changes are detected, a non-dismissible Alert Dialog appears warning of potential data loss.
    *   **Options:** Merge `dev` into `main` (performs checkout main -> merge dev -> optional push attempt), Delete `dev` (proceeds with overwrite), or Cancel.

2.  **Feature-Rich Git Tool (Plan 2):**
    *   **New Page:** `GitToolPage` accessible via a new action button in the `AiCodeAssistantPage` AppBar.
    *   **Architecture:** Separation of concerns using `GitService` for parsing command outputs and `GitToolController` for state management.
    *   **Features:**
        *   **Sidebar:** Displays Local and Remote branches. Allows checking out branches via double-tap or context menu.
        *   **History View:** Parsed commit list showing hash, author, date, and message. Includes a "Graph" mode utilizing `git log --graph` for visualization.
        *   **Diff/Details View:** Selecting a commit shows the list of changed files. Selecting a file displays the diff.
        *   **Actions:** Create a new branch from a selected commit.

### Implementation Details

I will create a dedicated `git` module structure under `lib/modules/git/` separating data (parsing), domain (models), and presentation (UI). The `GitClient` will be enhanced to support the necessary query commands.