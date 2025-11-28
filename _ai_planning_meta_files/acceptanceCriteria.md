-When the user starts a Plan implementation via the EditorFilePickerButton, a branch is always created with a name that:
- Is guaranteed to start with 'ai/'
- Contains only lowercase letters, digits, and hyphens
- Defaults to 'ai/<yyyyMMddHHmmss>' if the dialog is blank
The UI does not throw; it silently sanitizes invalid input (e.g., spaces, uppercase, slashes) into a safe git branch name.
-Before the new ai/ branch is created, the app captures and stores in GitWorkflowContext for the selected project root: (a) the current base branch (rev-parse --abbrev-ref HEAD) and (b) the base commit hash (rev-parse HEAD). After creation, the workingBranch is updated to the newly created branch. These three values are retrievable via getWorkingBranchForRoot/getBaseBranchForRoot/getBaseCommitForRoot.
-AiCodeJobManager continues to auto-add/commit updates on the working branch (if one is set). No regression: existing jobs still save their files and commit when a working branch is recorded; if no branch is recorded, they still save but skip commit, as before.
-A new JobType.gitSummary exists and is displayed in the job list with a clear label ("Git Summary") and icon. It produces a PersistableResult with a markdown report file saved into the project (routing .md without a folder to the planning meta dir).
-At the end of WorkflowOrchestrator.runAutoPlanCycle, a child summary job is scheduled under the plan job’s group. The markdown includes:
- Base branch and base commit
- Current branch at the time of summary creation
- Commits since base: value from git rev-list --count <base>..HEAD
- A Commit log section with git log --oneline <base>..HEAD
- A Changed files (name-status) section with git diff --name-status <base>..HEAD
- A Diffs per file section that iterates each path from name-status and inlines git diff <base>..HEAD -- <file> inside fenced ```diff blocks
If there are no commits since base, the summary explicitly says so and still shows the current branches and base info.
-If the repo is missing or the base commit wasn’t recorded (e.g., branch creation failed or user repository isn’t a git repo), the summary job succeeds with a markdown explaining the situation and advising to initialize git or create a branch first; no unhandled exceptions occur.
-The generated summary job is a child of the original plan job (parentId == planJob.id, groupId == planJob.id), has a useful titleSuffix (e.g., 'summary • iter N'), and appears in the history after the plan loop finishes. Opening the summary shows one markdown file containing all aggregated details and diffs.
-All new and modified files compile without analyzer errors. The application behavior remains unchanged for non-plan flows. No changes are made to image pipelines or unrelated UI paths. The plan workflow still runs as before, with the only addition being the final Git summary job.