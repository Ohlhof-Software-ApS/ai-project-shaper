Extend GitWorkflowContext to store baseBranch/baseCommit alongside workingBranch. Introduce GitBranchInfo with fields {String? workingBranch, String? baseBranch, String? baseCommit}. Replace the internal _branchByRoot with Map<String, GitBranchInfo>. Add:
- void setAllForRoot(String root, {required String workingBranch, required String baseBranch, required String baseCommit})
- void setPlanBaseForRoot(String root, {required String baseBranch, required String baseCommit})
- String? getWorkingBranchForRoot(String root)
- String? getBaseBranchForRoot(String root)
- String? getBaseCommitForRoot(String root)
Keep existing setBranchForRoot/getBranchForRoot as wrappers mapping to workingBranch for backward compatibility. Ensure ensureOnBranch() reads the workingBranch from the new store.

Add new JobType.gitSummary to the JobType enum and extend JobTypeX label/icon mappings. Use label “Git Summary” and an appropriate icon (e.g., Icons.history or Icons.description). Verify JobList doesn’t need special-casing (it already renders PersistableResult).

Create GitSummaryResult (extends PersistableResult) with constructor GitSummaryResult({required String markdown, String? fileName, String? commitMessage}). filesToPersist() should return a single markdown file. If fileName is empty, default to something like ai_git_summary_<timestamp>.md; relying on existing markdown routing will place it under kPlanningMetaDir when no explicit folder is included.

Create GitSummaryService with static Future<GitSummaryResult> build({required String projectRoot, required GitClient git, required String? baseBranch, required String? baseCommit, int? iteration}) that:
- Detects current branch via git rev-parse --abbrev-ref HEAD
- If baseCommit is missing or repo check fails, returns a GitSummaryResult with a markdown explaining missing repo/base context
- Else collects: commitCount (git rev-list --count base..HEAD), oneline log (git log --oneline base..HEAD), nameStatus (git diff --name-status base..HEAD), per-file diffs by parsing second column of nameStatus and calling git diff base..HEAD -- <file>
- Builds a markdown report with sections: header (base/current, commitCount), commit log, name-status, and a “Diffs per file” section with fenced ```diff blocks.
- Names the output file predictably, e.g., ai_git_summary_iter_<iter or final>_<yyyyMMddHHmmss>.md.

Hook the summary job into the end of WorkflowOrchestrator.runAutoPlanCycle. Track how many full apply->update->review cycles completed (performedIterations). After the loop ends (either tasks empty or max reached), schedule a child job via manager.startJob with type JobType.gitSummary, parentId and groupId equal to the plan job id, titleSuffix like 'summary • iter <performedIterations>', and generator that calls GitSummaryService.build() using GitWorkflowContext.instance.getBaseBranchForRoot(...) and getBaseCommitForRoot(...). Ensure errors are caught and converted into a markdown explanation rather than failing the job.

Harden branch creation in AiCodeAssistantPage for the Plan implementation flow:
- Replace _promptBranchName() to sanitize: lowercase, keep [a-z0-9-], collapse multiple dashes, trim, and ensure it starts with 'ai/'. If the dialog returns empty/null, auto-generate 'ai/<yyyyMMddHHmmss>' as fallback.
- Before creating the branch, capture baseBranch = git rev-parse --abbrev-ref HEAD and baseCommit = git rev-parse HEAD in the selected project root. Then run git checkout -b <finalBranch>.
- Store all values into GitWorkflowContext via setAllForRoot(root: ..., workingBranch: finalBranch, baseBranch: baseBranch, baseCommit: baseCommit).
- Change the current logic to always create the ai/ branch for Plan runs (no “skip branch” mode) as per spec. If any git command fails (non-repo, etc.), proceed with plan jobs but keep context empty; the summary job will emit a helpful message. Verify AiCodeJobManager still reads the working branch for auto-commits. Also adjust any getBranchForRoot calls to continue working (wrapper retained).