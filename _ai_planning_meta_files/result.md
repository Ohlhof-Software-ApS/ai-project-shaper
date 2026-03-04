## Implementation Plan: Pre-merge dirty-worktree commit exception for orchestration

### Request summary
You reported that the orchestrated flow failed to finalize merge with this checkout error on `dev`:

- local changes (e.g. `_raw.json`) would be overwritten by checkout
- merge finalization was skipped

You want to **keep** the existing rule that normally avoids broad commits outside the configured core folder, but add a **single exception**:

- **right before finalize merge attempt**, detect lingering unstaged/uncommitted files and commit **all** of them so branch checkout+merge can proceed.
- In all other situations, existing scoped commit behavior must remain unchanged.

---

### Current-state analysis (relevant code path)
- Final branch merge/cleanup is handled in:
  - `lib/modules/code_assistant_page/utils/workflow_orchestrator.dart`
  - method: `_finalizeWorkingBranchLifecycle(...)`
- Normal job auto-commit behavior is handled in:
  - `lib/modules/code_assistant_page/utils/job_manager.dart`
  - non-image jobs only commit when changes are in core folder (`_hasChangesInsideCoreFolder(...)`).

This explains your failure:
- Files like `_raw.json` can remain dirty (outside core folder),
- then finalize tries `checkout dev`,
- Git blocks checkout due to dirty worktree.

---

### Planned change
Add a dedicated pre-merge safety step in `WorkflowOrchestrator` finalize flow:

1. **Before checking out integration branch (`dev`)**, inspect working tree status.
2. If dirty, perform:
   - `git add -A`
   - `git commit -m <fixed finalize-prep message>`
3. This pre-merge commit is intentionally broad (all files), and only used in this finalize path.
4. If this prep step fails (except benign “nothing to commit”), abort finalize merge and log clearly.
5. Keep existing merge lifecycle behavior otherwise unchanged.
6. Do **not** alter normal scoped commit rules in `JobManager`.

---

### Why this fits the requirement
- It directly resolves checkout-blocking dirty state before merge.
- It keeps your scoped-commit policy as default behavior everywhere else.
- It adds the exception exactly at the required lifecycle point (just before finalize merge branch switching).

---

### Mapping: original plan prompt -> implementation tasks
You provided one change request (AC). I split it into 3 implementation tasks for clarity:

1. Implement a reusable finalize-only pre-merge dirty-worktree commit helper.
2. Integrate that helper into `_finalizeWorkingBranchLifecycle` immediately before checkout/merge.
3. Explicitly preserve/document that normal scoped commit rules remain in `JobManager`.

No scope expansion beyond the requested behavior.