# Plan: Add end-of-loop Git summary job and safer AI branch creation

This plan addresses the single PLAN comment in lib/main.dart:

> When a plan job chain finishes, we need add an extra summarizing job … store base branch name and base commit hash … force ai/ branch naming … generate a git summary (commit count, logs, changed files, diffs) against the base commit, and persist it as a standalone "summary job result".

I split this into three focused parts that map to the original PLAN:
- Part A (maps to: “update the branch creation … store base branch name and base commit hash … prefix ai/ … fallback name”): Implement robust branch name dialog and branch creation flow for Plan Implementation runs. Before creating the new branch, record the current base branch and base commit. Store all of this in a central GitWorkflowContext for later use.
- Part B (maps to: “new ‘summary job result’ class”): Introduce a dedicated GitSummaryResult (PersistableResult) that outputs a single markdown report with: base branch/commit, current branch, commits since base, oneline logs, name-status list, and per-file diffs. This keeps the summary portable and indexable in the job list.
- Part C (maps to: “add an extra summarizing job when the plan job chain finishes … compare <baseCommit>..HEAD … produce totals and diffs”): Hook the WorkflowOrchestrator to schedule a final Git summary job after the auto plan loop finishes (either because the review yields no more tasks or due to max iterations).

Key decisions and details:
- Always create an ai/ prefixed branch for the Plan Implementation flow. If user input is empty, generate ai/yyyyMMddHHmmss (lowercase, digits and dashes only; invalid chars are replaced with ‘-’ and multiple dashes collapse). This ensures clean grouping and git-safe naming.
- When user triggers Plan Implementation, capture baseBranch = git rev-parse --abbrev-ref HEAD and baseCommit = git rev-parse HEAD before creating the new branch. Store them in GitWorkflowContext along with workingBranch.
- Extend GitWorkflowContext to hold baseBranch/baseCommit in addition to workingBranch and expose getters. Retain setBranchForRoot/getBranchForRoot for backward compatibility, but internally back them with a GitBranchInfo structure.
- Add a new JobType.gitSummary with a distinct label/icon for the summary job. The summary job is a child of the plan group and persisted as markdown (routed to the project’s planning meta dir by existing markdown routing).
- The summary service runs: git rev-list --count <baseCommit>..HEAD, git log --oneline <baseCommit>..HEAD, git diff --name-status <baseCommit>..HEAD, then for each changed file git diff <baseCommit>..HEAD -- <file>. Fail gracefully if the project is not a repo or base data is missing.
- Scope: Automatic summary generation is wired into the automated plan workflow (runPlanWorkflowAuto). If the project is not a git repo or the base commit is unavailable, we still create a summary report explaining why diff data couldn’t be generated.

