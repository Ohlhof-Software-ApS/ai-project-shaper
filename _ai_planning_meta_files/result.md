I have planned the changes to the git workflow as requested. The plan involves three main modifications:

1.  **State Management**: Update `GitWorkflowContext` to store the name of the `integrationBranch` (e.g., `dev` or `dev_1`) alongside the working AI branch.
2.  **Initialization**: In `AiCodeAssistantPage` (specifically within the "Plan implementation" button logic), before checking out the AI feature branch, logic will be added to identify a unique `dev` branch name (incrementing suffixes if needed), create that branch pointing to the current HEAD, and store it in the context.
3.  **Finalization**: In `WorkflowOrchestrator`, after the AI planning/coding loop completes but before the summary generation, logic will be added to check out the integration branch, merge the AI feature branch into it, and delete the AI feature branch. The summary will then generate based on this integration branch.

This ensures a clean history where AI work happens on a temporary branch and lands on a stable integration branch upon success.