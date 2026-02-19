All 3 flows (Plan Implementation, Run Update Tests, Run Tests) must result in a single commit on the integration branch (usually `dev`) after merging.
-The merge process must use `git merge --squash` followed by `git commit`.
-The commit message for the squash merge should indicate which branch was merged (e.g., 'Merge (squash) ai/feature-x into dev').
-The temporary feature/QA branch must be deleted automatically after the merge using `git branch -D`.
-The QA workflows (Update Tests, Run Tests) must attempt to checkout `dev` as the base branch before creating their temporary `qa-...` branch. They should only use the current branch if `dev` does not exist.