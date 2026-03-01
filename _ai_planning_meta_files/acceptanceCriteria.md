`PlanHostScopeGuard.inspectTargetPath` (or its delegated shared inspector) returns `isBlocked == true` for normalized paths that are `read_only` or contain a `read_only` path segment (case-insensitive), and still blocks root `test/` and root `integration_test/` targets as before.
-When AI result persistence processes a file map containing both allowed and blocked paths, only allowed files are written; blocked files are not created/modified on disk.
-Blocked persistence targets do not cause a full job save crash by themselves; the save flow continues for other valid files.
-`TaskApplicator.apply` does not append TODOs to blocked paths and does not create blocked fallback files. Each blocked attempt is captured in report failures with path + reason.
-Plan-task apply jobs (manual apply and auto-loop apply) include blocked-target reporting that now reflects the full protected scope (test/integration_test/read_only).
-Manual single-task add from result viewer cannot write into blocked paths (including `read_only`), regardless of whether the target came from direct resolution, create-new path, or picked file.
-Non-blocked file targets continue to behave as before: TODO append/create and AI file persistence still succeed for valid paths.
-No implementation changes are introduced in `test/` or `integration_test/` folders as part of this scope.