## Implementation plan: replace manual picked scope folders with selectable project configs

### Scope merge / mapping
The user request contains three connected changes that should be implemented as one feature set:

1. **Remove the old “pick scope folder” feature end-to-end.**
   - This maps to all UI state/buttons/chips and all workflow entry points that currently accept manually picked folders.
   - The active config’s folder list becomes the only allowed workflow scope input.

2. **Make `coreProjectFolderName` a real list and make project configs selectable.**
   - The current snapshot already has partial support in `ProjectConfig.coreProjectFolderNames`, `ProjectConfigDescriptor`, and `ProjectConfigSnapshot`, but the editor UI still behaves mostly like a single-folder editor and workflows still pass manual `scopeFolderPaths` around.
   - The editor must expose active config selection and named config creation using `.ai_shaper.json` plus `.ai_shaper_{config_name}.json` files in the project root.

3. **Use a captured active config snapshot for every job/orchestration.**
   - When a job starts, resolve and validate the active config once, then attach that immutable snapshot to the job/group.
   - All snapshots, AI payload folder instructions, task application, scope guard, code persistence, and extension checks must use that captured snapshot, not global current project/config state that can change later.

### Current state observations
- `ProjectConfigProvider` already has a strong start for multi-config support and `ProjectConfigSnapshot`, but some call sites still fall back to first scope, root, or legacy behavior.
- `AiCodeAssistantPage` and `ConversationViewModal` still expose manual folder picking and `_pickedFolderPaths` state.
- `ProjectConfigEditorPage` still edits a singular `coreProjectFolderName` and lacks config load/change/add UI.
- `ProjectSnapshotBuilder`, provider payload helpers, task applicator, scope guard, and job saving still accept scope lists and sometimes recover through permissive fallbacks. These should be converted to config-snapshot-derived behavior.
- Existing internal names like `scopeFolderPaths` may remain as implementation details if they represent config folders, but all user-facing/manual pick semantics must be removed.

### Proposed implementation approach
1. **Finalize config snapshot as source of truth.** Ensure active config resolution validates the config file, folder list, folder readability, subfolder paths with slashes, per-folder effective extension policy, and additional instructions. Fail loudly with `ProjectConfigException`; do not silently default to `lib` when config is missing/broken during jobs.
2. **Attach config snapshots to jobs and groups.** Add immutable config snapshot metadata to `GenerationJob` and/or `GlobalJobStarter` group registry. Existing `scopeFolderPaths` can be derived from `snapshot.activeFolderAbsPaths`, but the original resolved snapshot should remain available for extension policy and debug/UI display.
3. **Remove picked scope UI and state.** The app should show the active config name button in the app bar and config editor; no “Pick Scope Folder” button/chips should remain in the assistant page or conversation modal.
4. **Update workflows to resolve config once.** Plan-from-prompt/comments, project discussion with attached code, task apply, update, review, and result persistence should all use the captured config snapshot. Project switching or config changes while jobs run must not mutate running jobs.
5. **Add auto-warn.** Add an `auto-warn` checkbox next to `always auto-run`. For each workflow job that attaches the current snapshot/code files and can lead to code file writes, display a modal with config name, active folders, allowed extensions, and every attached project file name. Cancel must prevent the job from starting.
6. **Modernize config editor.** Add config selector, add-config dialog, full config name display, list-based folder editor supporting `lib/module_1` style nested folders, and save to `coreProjectFolderNames`.

### Task tailoring
The change touches many files, so the tasks below are intentionally grouped into seven high-value implementation areas. Each task contains enough context to implement related dependent edits in nearby files where necessary.