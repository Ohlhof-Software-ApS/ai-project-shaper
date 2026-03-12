# Implementation Plan: Folder Picker and Core Folder Override

This plan replaces the manual "Grant access to project" checkbox with a dedicated folder picker, allowing users to scope the AI's snapshot context for generic questions or orchestrations. It also introduces a global override mechanism for the orchestration workflow to target specific directories (e.g., local packages) rather than the default `lib/` folder.

## Strategy & Reasoning

1.  **Directory Selection Mode**: We extend the existing `EditorFilePickerModalPage` and `EditorFilePickerButton` with a `pickDirectory` boolean. When true, file nodes are hidden, and directory nodes become selectable via their existing checkboxes. This strictly fulfills the requirement to use the existing file picker feature.
2.  **Global Override Registry**: Instead of plumbing a folder path through dozens of orchestration methods, we introduce a static dictionary `_overrideCoreProjectFolders` in `ProjectConfigProvider`. This maps project roots to their overridden core folder. The existing `ProjectConfigProvider.getCoreProjectFolderPath` will seamlessly return this override, naturally directing `PlanHostScopeGuard`, `AiDataSource`, and other core logic to respect the new scope.
3.  **UI Updates**: The `AiCodeAssistantPage` will hold state for the `_pickedFolderPath` and `_overrideCoreFolder`. We remove the old `_grantProjectAccess` checkbox. "Ask Generic Assistant" will now fetch the snapshot using `_pickedFolderPath` (if present) or the default core folder, passing it explicitly to `ProjectSnapshotBuilder`.
4.  **Resets on Project Change**: Changing projects via the top-left picker will reset local UI state and clear the global override registry for safety.

These changes keep the API signatures minimal while powerfully scoping AI context to exactly what the user needs.