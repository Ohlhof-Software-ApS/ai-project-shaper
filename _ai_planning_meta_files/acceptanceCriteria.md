When a user selects 'Ask Generic Assistant', the initial prompt and AI response are recorded into a new Conversation object and saved to `_ai_planning_meta_files/conversation_{id}/conversation.json`.
-The output Markdown file for a conversation is saved in the specific conversation folder with a unique answer ID in its name.
-If 'Grant access to project' is checked, the project snapshot is passed to the AI as a distinct context object for Gemini, and is concatenated to the prompt for OpenAI inside the data source.
-The project snapshot is only included once per conversation thread to save context tokens.
-When opening a 'Generic Assistant' job result in the JobResultViewer, a 'Respond to this result' button is visible if it belongs to a conversation.
-Clicking 'Respond to this result' closes the viewer, loads the conversation, and displays the active conversation info near the prompt input field.
-When OpenAI is selected and a conversation is active, submitting a 'Generic Assistant' prompt results in a graceful error message indicating that conversation history is only supported for Gemini.
-Every executed job result (CodeUpdate, Plan, SimpleText, etc.) persists a `_raw.json` file containing the complete original JSON response from the server.
-The `_raw.json` file is visible in the left file list of the JobResultViewer and its contents can be inspected.