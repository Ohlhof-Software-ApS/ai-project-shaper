# Acceptance review: Plan workflow, Git context and summary

I reviewed the provided project with focus on the new Plan flow, Git branch handling, and end-of-loop Git summary requirements. Below is a criterion-by-criterion assessment with file- and class-level references.

---

1) Always create an ai/ branch with a safe name; sanitize input; default when blank

- Where: lib/modules/code_assistant_page/code_assistant_page.dart (_AiCodeAssistantPageState, Plan implementation button)
- Implementation:
  - _promptBranchName() opens a simple text dialog. No validation errors are thrown here (good – sanitization is applied later).
  - _sanitizeAiBranchName(String?):
    - Lowercases, replaces all non [a-z0-9-] with dashes, collapses repeated dashes, trims leading/trailing dashes.
    - Ensures the branch name starts with ai/ by prepending ai/ to the sanitized suffix.
    - If suffix ends up empty, returns ai/<yyyyMMddHHmmss> using PersistantFileHelper.timestampYYYYMMddHHmmsss.
- Result: User input is silently sanitized to a safe Git branch name; invalid characters (spaces, uppercase, slashes, etc.) are normalized. A default ai/<timestamp> is used if the dialog is blank. This fully meets the requirement.

2) Capture base branch and commit before creating the ai/ branch; store in GitWorkflowContext

- Where: code_assistant_page.dart (same Plan flow block)
- Implementation:
  - Before creating the new branch: runs git rev-parse --abbrev-ref HEAD and git rev-parse HEAD via GitClient and stores the results into baseBranch/baseCommit.
  - Creates branch via git checkout -b <sanitized-branch>.
  - On success: GitWorkflowContext.instance.setAllForRoot(root, workingBranch: branch, baseBranch: baseBranch, baseCommit: baseCommit).
  - On failure: stores only base info via setPlanBaseForRoot(root, baseBranch, baseCommit).
- Where stored/retrieved: lib/modules/git/git_workflow_context.dart
  - Provides getWorkingBranchForRoot/getBaseBranchForRoot/getBaseCommitForRoot and setAllForRoot/setPlanBaseForRoot.
- Result: Base branch and commit are captured before the branch switch and stored; workingBranch is set when branch creation succeeds. Retrieval APIs are present. Fully meets the requirement.

3) AiCodeJobManager auto-add/commit on working branch; no regression when branch missing

- Where: lib/modules/code_assistant_page/utils/job_manager.dart (AiCodeJobManager._run)
- Implementation:
  - Looks up desiredBranch via GitWorkflowContext.instance.getBranchForRoot(job.basePathSnapshot) (backward-compatible wrapper returns workingBranch).
  - Tries ensureOnBranch before and after saving (GitWorkflowContext.ensureOnBranch), saves files regardless, and only git add/commit when a desiredBranch exists and ensureOnBranch returned true.
  - All git calls are wrapped in try/catch; failures are swallowed and do not break job flow.
- Result: When a working branch is registered, jobs are added/committed. If no branch exists or repo missing, jobs still save and skip commit. This matches the spec and preserves previous behavior. Fully meets the requirement.

4) New JobType.gitSummary exists, shows in job list with a label and icon, and writes a markdown report into the project (routed to planning meta dir)

- Current state:
  - Git summary data model and builder exist:
    - lib/modules/git/git_summary_result.dart (PersistableResult producing a single .md). When saved without a folder, PersistantFileHelper routes .md to _ai_planning_meta_files (lib/constants.dart exports kPlanningMetaDir, and routing is in PersistantFileHelper.ensureProjectRelative).
    - lib/modules/git/git_summary_service.dart builds a comprehensive markdown: base/current branches, commit count (git rev-list), oneline log, name-status, per-file diffs in ```diff fences.
  - Missing: The JobType enum does not yet define gitSummary and therefore the job cannot appear in the list with a label/icon.
- Result: Partially met. The report machinery is implemented, and markdown routing will place it in the planning meta dir. However, the JobType.gitSummary value and label/icon mapping are not added yet, so this job cannot be properly scheduled or listed.

5) End-of-cycle Git summary job scheduled under the plan job’s group

- Where: lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
- Current state:
  - Orchestrator implements the apply -> update -> review loop and stops based on tasks or max iterations.
  - There is a TODO at the bottom explicitly to hook the summary job scheduling (using GitSummaryService and GitWorkflowContext values).
  - No actual scheduling code exists yet; no JobType.gitSummary in the enum.
- Result: Not met. The summary job is not scheduled at the end of the plan cycle.

6) Summary content completeness; behavior when no commits since base or repo/base missing

- Where: lib/modules/git/git_summary_service.dart
- Behavior:
  - If repo check fails: returns a GitSummaryResult with markdown header “Not a git repository at <path>”. It does not yet explicitly advise to initialize git; acceptance requests a short guidance.
  - If base commit is missing: returns a GitSummaryResult with header “Missing base commit information” and shows md context (base branch/commit/current). The message mentions the inability to compute a summary but not explicit advice to create a branch, which would be easy to add.
  - When there are zero commits since base: commit count is printed (likely “0”), and the Commit log and Changed files sections display “(no commits)” and “(no changes)”. This clearly conveys no commits exist since base; explicit sentence “No commits since base” could be added to be perfectly aligned with the acceptance wording.
- Result: Functionally OK; slight text improvements recommended to match acceptance phrasing (“advise to initialize git or create a branch first” and an explicit “No commits since base” line).

7) New files compile; non-plan flows unchanged; image pipelines untouched

- The new Git classes (GitSummaryResult, GitSummaryService, GitWorkflowContext enhanced) are self-contained. No references to non-existent enums except the orchestrator’s TODO comment. The Planner UI changes do not affect unrelated UI paths and do not touch image flows. Test files still compile.
- Result: No analyzer errors are apparent from added code; non-plan flows remain unchanged.

---

Overall

- Fully met: Branch name sanitization and defaulting; base branch/commit capture; Git working branch commit behavior.
- Partially/not met: The new JobType.gitSummary is missing in the enum and label/icon mapping; the orchestrator does not yet schedule the summary job at the end of the plan cycle; summary text could add explicit advice when repo/base are missing and an explicit “no commits since base” line for clarity.

Implementing the tasks below will complete the acceptance criteria.
