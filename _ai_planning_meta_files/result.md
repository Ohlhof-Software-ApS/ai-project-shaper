### Review Report

All acceptance criteria have been successfully met. The implementation correctly transitions the project context configuration to a more granular, folder-based selection mechanism for both generic inquiries and orchestrated implementation plans.

**Criterion-by-Criterion Verdict:**
- **The 'Ask Generic Assistant' button now uses a 'Folder' picker button instead of the 'Grant access to project' checkbox.**
  *Fully Met.* The checkbox was removed and a new `EditorFilePickerButton` configured with `pickDirectory: true` has been added.

- **The file picker modal supports a `pickDirectory` mode where only directories are visible and they can be selected using checkboxes.**
  *Fully Met.* `EditorFilePickerModalPage` hides files when `pickDirectory` is true and replaces the indeterminate tristate checkbox logic with a direct directory selection mechanism.

- **When a folder is picked, a label next to the picker button shows its relative path. An 'x' button clears the pick.**
  *Fully Met.* The label correctly displays the relative path, and an `IconButton` to clear `_pickedFolderPath` is shown.

- **When no folder is picked, the label defaults to showing the core project folder from the config.**
  *Fully Met.* Falls back to `_displayCoreFolder`, which is reactively fetched from `ProjectConfigProvider`.

- **Clicking 'Ask Generic Assistant' unconditionally attaches the project snapshot using the picked folder (if set) or the configured core folder (if unset).**
  *Fully Met.* The logic explicitly passes `explicitPath` computed as `_pickedFolderPath ?? await ProjectConfigProvider.getCoreProjectFolderPath(...)` to the snapshot builder.

- **An 'Override project core folder' checkbox is placed directly above the plan buttons.**
  *Fully Met.* Found directly above the "Plan from Prompt" and "Plan from Comments" buttons.

- **When 'Override project core folder' is checked and a folder is picked, the orchestration workflow (including scope guards and AI context limits) correctly targets the picked folder instead of the default core folder.**
  *Fully Met.* `ProjectConfigProvider.setOverrideCoreProjectFolder` correctly overrides the root mapping which is subsequently used by `ProjectSnapshotBuilder` and `PlanHostScopeGuard` across orchestrated auto-loops.

- **Changing projects via the top-left picker resets the picked folder, the override checkbox, and any internal override states.**
  *Fully Met.* The `onProjectSelected` callback properly cleans up local states and removes the override mapping from the provider.

- **Editing the project config correctly updates the default core folder label when no explicit folder is picked.**
  *Fully Met.* The configuration editor triggers `_updateDisplayCoreFolder` upon saving, which properly updates the label.

Great work by the implementation team!