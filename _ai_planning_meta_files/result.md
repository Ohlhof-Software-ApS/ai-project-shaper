# Plan: finish config-based workflow scoping and remove pick-scope behavior

## Scope mapping

This plan merges the detached prompt with the prior review findings. The original requested end state is: **the active project config is the only source of truth for snapshot folders, write guards, allowed extensions, prompt scope instructions, task application, and orchestration behavior**. The old pick-scope-folder concept must disappear.

Current code already has several good foundations: `ProjectConfigSnapshot`, multiple root config discovery, active config names, config-based snapshot building in the main plan path, strict generated-code persistence for `CodeUpdateResult`, and a visible config button. However, the implementation is still incomplete because old current-scope/fallback behavior remains, the config editor still edits a single folder, and jobs/orchestrations do not carry an immutable full config snapshot.

## Main gaps to close

### 1. Config editor correctness

`ProjectConfigEditorPage` still exposes `coreProjectFolderName` as a single value, saves `coreProjectFolderNames: [coreFolder]`, rejects slash paths, and always writes root config edits to `.ai_shaper.json`. This breaks named config editing and nested folder support.

Required transition:
- Replace the single-folder UI state with a list editor for `coreProjectFolderNames`.
- Allow project-relative nested folder paths such as `lib/module_1`.
- Save edits to the currently selected root config source file, including `.ai_shaper_{name}.json`.
- Keep the active config name visible in the editor and app bar.

### 2. Immutable config snapshots for jobs and groups

The current code captures scope paths in `GlobalJobStarter`, but later stages still re-read the active config. This means switching config or editing config during an orchestration can affect later update/review/persistence stages.

Required transition:
- Add `ProjectConfigSnapshot` to `GenerationJob` and/or the group registry.
- Register the full snapshot at orchestration start.
- Reuse that snapshot for plan/update/review/task-apply/persistence/resume/rerun/manual auto-loop.
- Stop falling back to current active config for an already-started job/group.

### 3. Fail-closed config and snapshot behavior

Several helpers still silently fallback to root, `lib`, or “allow all” when config resolution fails. These violate the prompt’s no-silent-fallback requirement.

Required transition:
- Snapshot builders must fail if configured folders are missing/unreadable or extension policy cannot be resolved.
- AI data sources must not fallback from a failed selected scope to the active/root config.
- Prompt scope strings must never default to `'lib'` on empty scope policy.
- Plan/task/write guards must block or throw with a clear message when no valid config snapshot/scope policy exists.

### 4. Scope leaks in auxiliary flows

Some flows still operate on the whole project root or use current global state:
- marker cleanup traverses the whole root,
- Save Plan can target files outside configured folders,
- manual auto-loop does not preserve auto-warn/snapshot state,
- auto-warn happens after git branch creation in the plan workflow,
- old scope override/current-scope call sites remain.

Required transition:
- Scope-limit cleanup to the active snapshot folders.
- Validate Save Plan target against the active snapshot folders and extension policy.
- Move auto-warn before git branch side effects.
- Preserve auto-warn policy and config snapshot in manual/resume/rerun paths.
- Remove old pick-scope/current-scope remnants from UI and provider APIs where possible.

## Suggested implementation order

1. Fix the config editor first, because named configs and nested folder lists are foundational.
2. Add immutable config snapshot plumbing to jobs/groups and job persistence.
3. Replace fail-open fallbacks with explicit errors or blocked write decisions.
4. Scope-limit cleanup/save-plan/manual auto-loop and remove remaining pick-scope traces.

## Notes for the next implementation iteration

The tasks below intentionally focus on the highest-risk foundation changes first. The acceptance criteria cover the full requested end state, so later review iterations can continue closing anything not completed in this pass.