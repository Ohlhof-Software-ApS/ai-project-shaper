I will update the `AiCodeAssistantPage` to include a "Grant access to project" checkbox next to the "Ask Generic Assistant" button. When enabled, the application will generate a full project snapshot (filtering for relevant code files) and prepend it to the user's prompt with the specified context message before sending it to the Generic Assistant. This allows the AI to answer questions with full awareness of the current project codebase.

### Changes

1.  **State Management**: Added `_grantProjectAccess` boolean to track the checkbox state.
2.  **UI Update**: Inserted a `Checkbox` and label above the "Ask Generic Assistant" button.
3.  **Logic Update**: Modified the button's `onPressed` handler to asynchronously build the project snapshot using `ProjectSnapshotBuilder` when the checkbox is checked, and construct the enhanced prompt: `"These are all the project's code files in a single string. Use it for additional context to answer the question : {userPrompt}\n\n{snapshot}"`.