# Applied tasks report

- Applied tasks: 1
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Gate the Assets UI to CodeUpdateResult only: 1) Introduce a private bool field _isCodeUpdateResult = false in _JobResultViewerState. 2) In _refreshFromJob(GenerationJob job), set _isCodeUpdateResult = res is CodeUpdateResult; reset it to false for any other result types. 3) In _buildLeftPane(BuildContext), change the logic so that any Assets-related UI (both the 50/50 files/assets layout and the small “Assets (0) • no images required” footer) is rendered only when _isCodeUpdateResult is true. Concretely: - If !_isCodeUpdateResult: return the Files-only container (current _SideFileList block) and do not render any Assets footer/section. - Else if _isCodeUpdateResult && _assetNames.isEmpty: render Files list + the small Assets (0) footer as currently implemented. - Else if _isCodeUpdateResult && _assetNames.isNotEmpty: render the two Expanded sections (Files and Assets) as currently implemented. 4) Ensure _isAssetPromptMode is false by default on refresh (already done) and remains unreachable when _isCodeUpdateResult is false because the assets list won’t be built/tappable. 5) Build and verify that ImageResult-only jobs show no Assets UI at all, and CodePlanResult/CodeEvaluationResult jobs maintain their panels without any Assets UI showing.
