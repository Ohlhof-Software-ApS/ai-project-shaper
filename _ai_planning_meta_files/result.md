## Implementation Plan: Replace manual scope picking with active project configs

### Scope merge / original request mapping
- **Remove pick scope folder end-to-end** maps to removing all user/API/mobile/manual workflow scope selection and making active config folders the only source for snapshots, task application, scope guard, persistence, and AI payload folder policy.
- **`coreProjectFolderName` becomes a list** maps to changing the root config schema to `coreProjectFolderNames`, preserving slash-separated subfolder paths like `lib/module_1` as nested paths.
- **Multiple root configs** maps to config discovery/selection around `.ai_shaper.json` as `default` and named configs as `.ai_shaper_{config_name}.json`.
- **Auto-warn** maps to a new boolean beside `always auto-run`, a modal snapshot/debug confirmation before every code-context AI request, and cancellation behavior that prevents the job/subjob from starting.
- **Frozen config per job/orchestration** maps to immutable active-config snapshots attached to jobs/groups and used instead of mutable provider/global project state.

### Design direction
1. Introduce a config-file-aware `ProjectConfig` model with `coreProjectFolderNames: List<String>`, active config state per project root, config discovery, named config creation, and an immutable `ProjectConfigSnapshot` containing config name, config file path, root path, folder policies, allowed extensions, and additional instructions.
2. Refactor all code-context workflows to resolve exactly one config snapshot at workflow/job start and then pass it through jobs, group orchestration, snapshot building, AI payload policy, task application, strict persistence, and review/update loops.
3. Remove all UI/API/mobile scope folder selection. The only way to change included folders is to change/select the active project config.
4. Make invalid config/folder state fail closed with an explicit failed job/snackbar/message. Remove `lib`, `src`, root, first-scope, and out-of-scope fallbacks from job-critical paths.
5. Update the project config editor so configs are pickable, creatable, and clearly labeled, and so folder lists can contain nested slash paths.
6. Add auto-warn debug confirmation before any request that attaches code files as the snapshot, including plan, project discussion, update, and review steps in orchestration.

No new image assets are required.