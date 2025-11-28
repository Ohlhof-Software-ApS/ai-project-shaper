Add a new JobType.gitSummary and provide label/icon mappings so it displays in the job list. Details:
- In the JobType enum, add `gitSummary` at the end to avoid shifting existing indexes.
- In JobTypeX.label switch, map to 'Git Summary'.
- In JobTypeX.icon switch, map to Icons.history (or Icons.description) for a clear summary visual.
- Verify JobList uses .label and .icon (it does) so no additional UI changes are needed.

Schedule the final Git Summary job at the end of WorkflowOrchestrator.runAutoPlanCycle. Implementation steps:
- Track the number of fully completed apply->update->review cycles. For example: introduce `int performedIterations = 0;` and increment it after a successful review step each loop.
- After the loop (regardless of stop reason), schedule a child job:
  ```dart
  final baseBranch = GitWorkflowContext.instance.getBaseBranchForRoot(root);
  final baseCommit = GitWorkflowContext.instance.getBaseCommitForRoot(root);
  final git = const GitClient();
  manager.startJob(
    type: JobType.gitSummary,
    prompt: 'Git summary',
    generator: (_) => GitSummaryService.build(
      projectRoot: root,
      git: git,
      baseBranch: baseBranch,
      baseCommit: baseCommit,
      iteration: performedIterations,
    ),
    basePathSnapshot: root,
    titleSuffix: 'summary • iter $performedIterations',
    parentId: planJob.id,
    groupId: planJob.id,
    iteration: performedIterations == 0 ? null : performedIterations,
  );
  ```
- Add imports: `git_client.dart`, `git_summary_service.dart`, and `git_workflow_context.dart` at top of file.
- Ensure errors from build() are converted to a GitSummaryResult internally (already handled) so no try/catch is necessary here.

Tighten GitSummaryService text to match acceptance phrasing for edge cases:
- If repo is missing: return markdown that includes advice, e.g., "This folder is not a git repository. Initialize git (git init) and create a branch first, then run the plan summary again.".
- If base commit is missing: state that base commit wasn’t recorded and advise to create an ai/ branch first from the Plan flow, then re-run, e.g., "No recorded base commit. Create an ai/ branch from the Plan button to record base and run changes; then re-run summary.".
- When commitCount == 0: under the 'Commits since base' section, print `0` (current behavior) and additionally add a line like "No commits since base" so it’s explicit.
- Keep existing sections for oneline log, name-status, and per-file diffs; they already show '(no commits)' / '(no changes)' / '(no changes to diff)' when empty. 
- Keep file naming with iteration/final suffix via _fileName().