### Implementation Plan: Finalizing Config-Based Scope Architecture

The previous implementation made excellent progress on the backend architecture, introducing multi-config discovery and config snapshots. However, several critical gaps remain, particularly regarding how snapshots are preserved throughout orchestrations, the UI for the folder list, and lingering legacy fallbacks.

This plan addresses the AI reviewer's feedback through 4 targeted tasks:

1.  **Config Editor UI & Persistence:** We will upgrade the config editor to handle a true list of folder paths (supporting nested paths with slashes) and fix the bug where named configs save over the default `.ai_shaper.json`.
2.  **Deterministic Snapshot Threading:** We will replace the string-based scope registry in `GlobalJobStarter` with full `ProjectConfigSnapshot` storage. `GenerationJob` will store this snapshot, ensuring an orchestration always uses the exact config state it started with.
3.  **Fail-Closed AI Data Sources:** `OpenAiDataSource` and `GeminiDataSource` will be refactored to accept the `ProjectConfigSnapshot` directly, removing dangerous silent fallbacks to `'lib'` or root configs when resolution fails.
4.  **Scope Leak Closures:** We will remove all obsolete "override core folder" logic from the main UI, restrict `savePlan` and `MarkerCommentCleaner` to the active config snapshot's folders, and properly cancel groups when auto-warn is aborted.