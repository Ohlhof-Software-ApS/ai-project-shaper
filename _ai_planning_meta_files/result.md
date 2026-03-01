## Implementation Plan: Enforce `read_only` Write Guard Across AI Output Persistence

### Request understanding
You currently **instruct** the AI not to modify files under `read_only` paths, but that is only a prompt-level safeguard. The requested change is a **runtime validation guard** so that even if the AI returns forbidden paths, those files are not written.

You also asked that this be implemented the same style as existing `test/` and `integration_test/` host-scope guarding, and explicitly applied to:
- normal AI result persistence (file paths returned by API results), and
- local apply-tasks flow (plan-result task/file pairs).

---

### How I split the scope
The prompt is one cohesive request, but I split it into 5 implementation scopes for clarity and safer rollout:

1. **Central guard policy extension**
   - Extend current path inspection to include `read_only` folder blocking (in addition to existing test guards).
2. **Persistence boundary enforcement**
   - Apply guard right before writing AI result files to disk.
3. **Task applicator enforcement**
   - Apply guard to local `TaskApplicator` writes (existing file and create-new fallback).
4. **Manual single-task write enforcement**
   - Ensure result-viewer manual add-task flow also cannot write blocked paths.
5. **Workflow/reporting consistency**
   - Keep workflow-generated markdown/log messaging aligned with expanded guard scope.

This is a split only for execution structure; functionally, it remains one merged change set.

---

### Proposed technical approach

#### 1) Extend the host-scope path guard to include `read_only`
- In `PlanHostScopeGuard.inspectTargetPath` (or a delegated internal helper), add a block rule:
  - block if normalized path is exactly `read_only` or contains a path segment `/read_only/` (case-insensitive).
- Keep existing root `test/` and root `integration_test/` checks unchanged.
- Update reason strings and markdown block summary text so they no longer imply only test-surface protection.

#### 2) Enforce guard on AI result file persistence
- In `PersistableResult.saveToDisk`, before each write (project-root mode), inspect target path with the same guard.
- If blocked:
  - skip write,
  - do not crash the whole save operation,
  - emit clear diagnostics (console/log context and reason).
- If allowed:
  - preserve current behavior.

#### 3) Enforce guard inside `TaskApplicator.apply`
- Validate each resolved target path before append/create.
- Also validate create-new fallback target path before filesystem creation.
- For blocked targets:
  - do not append/create,
  - add human-readable failure entry to report.

#### 4) Enforce guard in manual per-task add flow
- In `JobResultViewer._handleAddTask`, apply guard for all task sources before any write path is used (including create-new and picked file branches).
- Keep existing user feedback pattern (snackbar + reason), but ensure `read_only` blocking is included.

#### 5) Keep orchestration reporting aligned
- In auto/resume workflows, ensure blocked-task markdown/report text consistently reflects expanded host-scope policy (test + integration_test + read_only).

---

### Notes / risk handling
- This is intentionally simple and policy-driven (no premature abstractions).
- Behavior should be **fail-safe on blocked targets** (skip write), while still allowing non-blocked files to persist.
- No test-folder changes are planned, matching your project planning rules.
