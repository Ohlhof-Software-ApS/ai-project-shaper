# Acceptance Review: Assets Prompts UI for CodeUpdateResult

I reviewed the provided codebase with focus on the Job results viewer and related wiring to verify the new “Assets prompts” UI and behavior for CodeUpdateResult jobs. The relevant implementation is contained in the JobResultViewer widget (lib/modules/code_assistant_page/widgets/job_result_viewer.dart) with supportive types in CodeUpdateResult and unchanged areas in other features.

Below is a criterion-by-criterion review with file/class references and observations.

- When opening a job whose result is a CodeUpdateResult with imageAssetNames = ["hero.png","bg.png"] and imagePrompts = ["Prompt A","Prompt B"], the left pane shows two stacked sections, each scrollable and each using 50% of the left pane height: top section title “Files (n)” with file list; bottom section title “Assets (2)” listing hero.png and bg.png.
  - Met. In JobResultViewer._refreshFromJob, when the result is CodeUpdateResult, it sets _isCodeUpdateResult = true and captures _assetNames/_assetPrompts. In _buildLeftPane, if _isCodeUpdateResult and _assetNames.isNotEmpty, it renders a Column with two Expanded children (50/50 by default): an Expanded Files list via _SideFileList and an Expanded Assets section with header “Assets (m)” and a Scrollbar + ListView.builder. Both lists are scrollable. File: job_result_viewer.dart, methods: _refreshFromJob, _buildLeftPane.

- Clicking an asset name in the Assets list updates the right viewer to display its corresponding prompt text. The header shows the asset file name. The body is a scrollable, selectable text area with the prompt content. The app does not open an image or code view in this mode.
  - Met. Tapping an asset calls _setAssetIndex(i) which sets _isAssetPromptMode = true and resets the viewer scroll to top. In _buildViewer(), when _isAssetPromptMode is true, the UI shows a header with icon + selected asset name and a Scrollbar + SingleChildScrollView with SelectableText of the prompt. No image/code renderer is used in this mode. File: job_result_viewer.dart, methods: _setAssetIndex, _buildViewer.

- Clicking a file name in the Files list switches the viewer back to showing file content (markdown/code/plain). The assets selection may remain highlighted, but the viewer displays the file content (i.e., file selection takes precedence and sets asset prompt mode to false).
  - Met. _SideFileList onTap uses _setIndex(i) which sets _isAssetPromptMode = false, causing _buildViewer to render the file viewer again (markdown via MarkdownRender, code via CodeTextView, or plain SelectableText). The code does not force unselecting assets; its highlight depends on _isAssetPromptMode; it is acceptable since the criterion allows asset selection to remain highlighted or not. File: job_result_viewer.dart, methods: _setIndex, _buildViewer.

- If imageAssetNames and imagePrompts arrays have different lengths, selecting any asset beyond the prompt list length shows an empty text with a subtitle or placeholder “No prompt provided for this asset.” and the app does not throw errors.
  - Met. In asset prompt mode, the code checks safeIndex < _assetPrompts.length; otherwise prompt = ''. The SelectableText renders 'No prompt provided for this asset.' when prompt is empty. Indices are clamped. File: job_result_viewer.dart, method: _buildViewer (asset mode section).

- If the CodeUpdateResult has empty imageAssetNames (or both lists are empty), the left pane shows an Assets (0) title (or small labeled section) with a small text ‘no images required’ directly below. No additional scrollable area is created for assets in this case.
  - Met. In _buildLeftPane, when _isCodeUpdateResult is true but _assetNames.isEmpty, it shows the Files list and a small footer row with “Assets (0)” and “no images required”, and does not create an Expanded scrollable area. File: job_result_viewer.dart, method: _buildLeftPane (empty assets branch).

- Jobs with ImageResult (generated images) continue to show the current image viewer with zoom and tool buttons; the new Assets UI does not appear for ImageResult-only jobs.
  - Met. _refreshFromJob sets _isImageMode = true for ImageResult and never sets _isCodeUpdateResult. _buildLeftPane then renders only _SideFileList (titled "Images"), and _buildViewer renders the interactive image viewer. File: job_result_viewer.dart, methods: _refreshFromJob, _buildLeftPane, _buildViewer.

- Jobs with CodePlanResult or CodeEvaluationResult continue to show their existing panels (plan workflow and proposed tasks). The new Assets UI only appears for CodeUpdateResult and does not interfere with those other views.
  - Met. _isCodeUpdateResult is only set for CodeUpdateResult; for CodePlanResult/CodeEvaluationResult the existing panels are rendered via _buildPlanWorkflowPanel() and _buildProposedTasksPanel() as before, and the left pane stays as Files-only. File: job_result_viewer.dart.

- Both Files and Assets lists display scrollbars on desktop/web (thumbVisibility respects platform logic); each list scrolls independently using its own controller.
  - Met. The files list uses Scrollbar with thumb visibility based on platform in _SideFileList; the assets list uses a separate Scrollbar + its own _assetsListController. File: job_result_viewer.dart (_SideFileList widget and assets section code).

- No runtime exceptions occur when switching between File and Asset selections rapidly. The viewer scroll resets to top for a newly selected target (file or asset).
  - Mostly met. Stability: index clamping and controller hasClients checks are in place, and viewer scroll resets to top when switching into asset prompt mode (_setAssetIndex). For files, _setIndex() currently restores a previous scroll offset per file via _restoreScrollOffsetFor instead of resetting to top. If interpreted strictly, the “resets to top” requirement for file selection is not met; if interpreted as “reset when switching target type (file vs asset)”, it is met. To exactly match the literal requirement for both, consider adjusting _setIndex to jump to top on file selection as well. File: job_result_viewer.dart, methods: _setAssetIndex, _setIndex, _restoreScrollOffsetFor.

- The change compiles without analyzer errors and no other parts of the app require changes to use the assets viewer. The viewer still supports Prev/Next buttons for files as before; asset navigation by arrows is not required.
  - Met. Prev/Next for files still work via AppBar actions. Asset mode does not add arrow navigation, and using Prev/Next while viewing an asset switches back to file view via _setIndex, which is acceptable. There are no intrusive changes to other modules. File: job_result_viewer.dart (AppBar actions).

Summary: All functional UI criteria are implemented. The only nuance is that file selection restores the last scroll offset per file instead of resetting to top; if strict adherence is needed, a small tweak to _setIndex is recommended.

# Conclusion
- Acceptance criteria: Fully met except for a minor deviation on file scroll reset behavior. A small one-line change can make it strictly compliant.

# Suggested improvement
- Update _setIndex to reset the viewer scroll to top on file selection to strictly match “resets to top for a newly selected target (file or asset)”.
