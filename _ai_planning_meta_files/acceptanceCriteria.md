The 'Ask Generic Assistant' area contains a checkbox labeled 'Grant access to project'.
-Toggling the checkbox updates the UI state correctly.
-When the checkbox is UNCHECKED, clicking 'Ask Generic Assistant' sends only the text input to the AI.
-When the checkbox is CHECKED, clicking 'Ask Generic Assistant' triggers a project snapshot generation.
-The prompt sent to the AI when checked follows the format: 'These are all the project's code files in a single string. Use it for additional context to answer the question : {user_input}\n\n{code_snapshot}'.
-The snapshot includes relevant project files (dart, yaml, etc.) via `ProjectSnapshotBuilder`.