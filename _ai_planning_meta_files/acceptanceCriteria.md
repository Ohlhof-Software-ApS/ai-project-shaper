The UI must display two separate buttons: 'Run Update Tests' and 'Run Tests' in the AI Assistant page.
-Clicking 'Run Update Tests' must trigger the `runUpdateLoop` in the orchestrator, creating a git branch named `ai/qa-update-{timestamp}`.
-The Update flow must perform the iterative test improvement loop and end with a summary file named `qa_update_summary_{reverse_timestamp}.md` saved to disk and committed.
-Clicking 'Run Tests' must trigger the `runExecutionLoop` in the orchestrator, creating a git branch named `ai/qa-run-{timestamp}`.
-The Run flow must execute integration tests, perform visual reviews, and end with a summary file named `qa_execution_summary_{reverse_timestamp}.md` saved to disk and committed.
-Both summary files must contain relevant information specific to their flow (updates made vs. test execution results).
-The reverse timestamp in filenames must be the standard timestamp string reversed (e.g., if ts is '2023...', reverse is '...3202').