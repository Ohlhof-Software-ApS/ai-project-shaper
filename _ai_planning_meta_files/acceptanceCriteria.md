The 'Ask Generic Assistant' button now uses a 'Folder' picker button instead of the 'Grant access to project' checkbox.
-The file picker modal supports a `pickDirectory` mode where only directories are visible and they can be selected using checkboxes.
-When a folder is picked, a label next to the picker button shows its relative path. An 'x' button clears the pick.
-When no folder is picked, the label defaults to showing the core project folder from the config.
-Clicking 'Ask Generic Assistant' unconditionally attaches the project snapshot using the picked folder (if set) or the configured core folder (if unset).
-An 'Override project core folder' checkbox is placed directly above the plan buttons.
-When 'Override project core folder' is checked and a folder is picked, the orchestration workflow (including scope guards and AI context limits) correctly targets the picked folder instead of the default core folder.
-Changing projects via the top-left picker resets the picked folder, the override checkbox, and any internal override states.
-Editing the project config correctly updates the default core folder label when no explicit folder is picked.