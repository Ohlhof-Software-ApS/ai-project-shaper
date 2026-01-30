## Plan: Add Assets (image prompts) to Job Result Viewer

Original //PLAN comment:
“Update the job detail viewer modal to also display entries in the imageAssetNames and imagePrompts for a CodeUpdateResult object being viewed. As both lists correspond, add small section in a separate scrollable list below Files (n) called Assets (m) (so both the scrollable Files and scrollable Assets take 50% of the side bar in space with both being an Expanded in a Column if the Assets lists in the CodeUpdateResult each contain at least one item). Like for Files display the Image name in the List View and when selected show the corresponding imagePrompt (same index) in the result viewer detail selection. When the two image lists are empty show a small indication 'no images required'.”

I split this into actionable parts:
1) Detect and extract assets in JobResultViewer from CodeUpdateResult
2) Left pane changes: add an Assets (m) list below Files (n)
3) Selection behavior: selecting an asset shows its image prompt in the right viewer
4) Empty state: show “no images required” when both image lists are empty

How they map to the original plan:
- “display entries in the imageAssetNames and imagePrompts” → Parts 1, 3
- “separate scrollable list below Files (n) called Assets (m) … take 50% each” → Part 2
- “when selected show the corresponding imagePrompt in the result viewer detail selection” → Part 3
- “when the two image lists are empty show … ‘no images required’” → Part 4

### Key Decisions and Implementation Notes
- Keep current Files list unchanged; add a dedicated Assets list when CodeUpdateResult has assets.
- When assets are present, the left pane becomes a Column with two Expanded sections: Files and Assets, each scrollable (50/50 height). If no assets, Files shows as before and a small note appears under a titled Assets (0) header: “no images required”.
- Selecting an asset switches the right viewer into an "asset prompt mode": header shows the asset file name and the body renders the corresponding imagePrompt (monospace, scrollable, selectable). Selecting a file switches back to the normal viewer mode.
- If lengths of imageAssetNames vs imagePrompts mismatch, render prompt as empty text with a short placeholder message in the viewer.
- No changes to ImageResult flow or CodePlan/Review flows.

