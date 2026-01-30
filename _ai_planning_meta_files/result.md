Assessment of the new Assets UI against the acceptance criteria

I reviewed the implementation centered in lib/modules/code_assistant_page/widgets/job_result_viewer.dart (JobResultViewer) and how it integrates with the rest of the app (job list, result types, data models). Below is a criterion-by-criterion evaluation, including the relevant classes and files.

1) When opening a job (CodeUpdateResult) with imageAssetNames=["hero.png","bg.png"] and imagePrompts=["Prompt A","Prompt B"], the left pane shows two stacked sections, each scrollable and each using 50% of the left pane height: top section title “Files (n)” with file list; bottom section title “Assets (2)” listing hero.png and bg.png.
- Status: Met.
- Why: In JobResultViewer._buildLeftPane, when _assetNames.isNotEmpty, it builds a Column with two Expanded children (files and assets), each scrollable with independent controllers. The header shows “Assets (${_assetNames.length})” and the ListView lists the asset names. The files section uses _SideFileList.
- Files: lib/modules/code_assistant_page/widgets/job_result_viewer.dart

2) Clicking an asset name in the Assets list updates the right viewer to display its corresponding prompt text. The header shows the asset file name; the body is scrollable/selectable text with the prompt; the app does not open an image or code view in this mode.
- Status: Met.
- Why: _setAssetIndex() sets _isAssetPromptMode=true and resets viewer scroll to top. _buildViewer() checks _isAssetPromptMode and renders a header with insert_photo_outlined icon + asset file name and a SelectableText with the prompt. No code/image rendering is used in this mode.
- Files: job_result_viewer.dart

3) Clicking a file name in the Files list switches the viewer back to showing file content (markdown/code/plain). Assets selection may remain highlighted, but the viewer displays the file content (file selection takes precedence and sets asset prompt mode to false).
- Status: Met (with a minor visual nuance).
- Why: _setIndex() sets _isAssetPromptMode=false; the viewer switches to file content. The assets highlight currently only appears when _isAssetPromptMode is true (the selected state in the assets list is i == _selectedAssetIndex && _isAssetPromptMode), so highlight disappears when switching to files. The requirement allows highlight to remain or not; functionally, file selection has precedence.
- Files: job_result_viewer.dart

4) If imageAssetNames and imagePrompts have different lengths, selecting any asset beyond the prompt list length shows empty text with the placeholder “No prompt provided for this asset.” and the app does not throw errors.
- Status: Met.
- Why: In _buildViewer() asset mode, prompt is set to '' if safeIndex >= _assetPrompts.length. The text body shows 'No prompt provided for this asset.' when prompt.trim().isEmpty.
- Files: job_result_viewer.dart

5) If the CodeUpdateResult has empty imageAssetNames (or both lists are empty), the left pane shows an Assets (0) title with a small text ‘no images required’. No additional scrollable area is created for assets in this case.
- Status: Met (for CodeUpdateResult). See caveat in criterion 7.
- Why: _buildLeftPane() shows a small footer “Assets (0)” + “no images required” when _assetNames.isEmpty. It does not create an extra scrolling section for assets in this case.
- Files: job_result_viewer.dart

6) Jobs with ImageResult (generated images) continue to show the current image viewer with zoom and tool buttons; the new Assets UI does not appear for ImageResult-only jobs.
- Status: Not fully met.
- Why: For ImageResult, _assetNames remains empty, but _buildLeftPane() still shows the small “Assets (0) no images required” footer. The acceptance criteria require that the new Assets UI does not appear at all for ImageResult-only jobs; even the (0) stub should be suppressed. A small gating change is needed so that any assets UI (including the (0) line) is shown only when the current result is a CodeUpdateResult.
- Files: job_result_viewer.dart

7) Jobs with CodePlanResult or CodeEvaluationResult continue to show their existing panels (plan workflow and proposed tasks). The new Assets UI only appears for CodeUpdateResult and does not interfere with those other views.
- Status: Partially met.
- Why: Plan/Evaluation panels are preserved (see _buildPlanWorkflowPanel and _buildProposedTasksPanel). However, as with ImageResult, when the result is not a CodeUpdateResult, _buildLeftPane() still renders the small “Assets (0) no images required” footer. The spec says the new Assets UI only appears for CodeUpdateResult. We need to limit rendering of any assets UI to CodeUpdateResult.
- Files: job_result_viewer.dart

8) Both Files and Assets lists display scrollbars on desktop/web; each list scrolls independently using its own controller.
- Status: Met.
- Why: Files list uses _leftListController and a Scrollbar with platform-appropriate thumb visibility. Assets list uses its own _assetsListController and Scrollbar. Both are independent.
- Files: job_result_viewer.dart

9) No runtime exceptions occur when switching between File and Asset selections rapidly. The viewer scroll resets to top for a newly selected target (file or asset).
- Status: Largely met.
- Why: Index clamping and try/catch around jumpTo prevent OOB and exceptions. Asset selection explicitly jumps to top. For file selection, the code preserves per-file scroll offsets; on first select this is top. This behavior is stable and has no known exceptions in the implementation.
- Files: job_result_viewer.dart

10) The change compiles without analyzer errors and no other parts of the app require changes to use the assets viewer. The viewer still supports Prev/Next buttons for files; asset navigation by arrows is not required.
- Status: Met.
- Why: Prev/Next file controls remain as implemented. No changes outside JobResultViewer are required to use the assets viewer.
- Files: job_result_viewer.dart

Summary of gaps
- The only substantive gap is that the Assets UI appears (as an Assets (0) footer) for results other than CodeUpdateResult (e.g., ImageResult, CodePlanResult, CodeEvaluationResult). The acceptance criteria require the Assets UI to appear only for CodeUpdateResult jobs. Fix: gate the rendering of any Assets UI behind a "current result is CodeUpdateResult" flag.

Proposed changes
- Add a boolean flag (e.g., _isCodeUpdateResult) to JobResultViewerState and set it in _refreshFromJob() only when the current job result is a CodeUpdateResult.
- In _buildLeftPane(), render any Assets-related UI (both the 50/50 split and the small “Assets (0)” footer) only if _isCodeUpdateResult is true. For other result types, render only the Files list pane without any Assets section/footer. This satisfies criteria 6 and 7 while keeping all other behaviors intact.

All other acceptance points are met by the current code.
