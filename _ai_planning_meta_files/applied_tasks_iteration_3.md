# Applied tasks report

- Applied tasks: 1
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - In JobResultViewer, ensure the viewer scroll resets to the top when a file is selected, not only when switching to asset prompt mode. Modify _setIndex(int idx) to remove the call to _restoreScrollOffsetFor and instead schedule a post-frame jumpTo(0) on the active viewer ScrollController. Concretely: after setting _selectedIndex and _isAssetPromptMode = false, add a WidgetsBinding.instance.addPostFrameCallback that calls _activeViewerControllerForCurrent().jumpTo(0) inside a try/catch if hasClients. This aligns behavior with the acceptance criteria that the viewer resets to top for a newly selected target (file or asset).
