import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/code_assistant_page.dart';
import 'package:flutter/material.dart';

void main() {
  final keyIsUnknown = kOpenAiApiKey.contains(kUnknown);
  print('open ai key is know: ${!keyIsUnknown}');
  final geminiKeyIsUnknown = kGeminiApiKey.contains(kUnknown);
  print('gemini key is know: ${!geminiKeyIsUnknown}');
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Project Shaper',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const AiCodeAssistantPage(),
    );
  }
}
//TODO In _refreshFromJob, reset asset state for any new job. If job.result is CodeUpdateResult, copy its imageAssetNames/imagePrompts into _assetNames/_assetPrompts. If non-empty, set _selectedAssetIndex = 0; keep _isAssetPromptMode = false by default. Ensure scroll reset after refresh also resets viewer scroll for asset mode (jumpTo 0 when switching modes).
//TODO Add a setter _setAssetIndex(int idx) that updates _selectedAssetIndex, sets _isAssetPromptMode = true, and scrolls the viewer controller to top. Also modify _setIndex(int idx) (file selection) to set _isAssetPromptMode = false (so file content shows again) and preserve existing scroll offset logic for files.
//TODO Replace the left pane build in build() where _SideFileList is directly used with a container that renders: - If _assetNames.isEmpty: render the existing _SideFileList in a fixed container and then a small untitled Assets (0) footer with the text “no images required”. - If _assetNames.isNotEmpty: render a Column with two Expanded sections: (A) Files list using _SideFileList and (B) a new Assets list: header “Assets (m)” + Scrollbar + ListView.builder of _assetNames where tapping calls _setAssetIndex(i). Highlight the selected asset index similarly to files. Both Expanded sections take equal space to satisfy 50/50 height. Ensure both lists have their own controllers (existing left list controller for Files, new _assetsListController for Assets).
//TODO Implement the asset-prompt viewer mode in _buildViewer(): - If _isImageMode is true, keep current image flow. - Else if _isAssetPromptMode is true: show a header bar with an image/file icon and the selected asset name, and render the corresponding prompt (_assetPrompts[_selectedAssetIndex] if present, else an empty string) as selectable/scrollable text using _viewerScrollController. This mirrors the non-markdown/plain text rendering used for files. - Else fall back to the existing file viewer (markdown/dart/plain).
//TODO Guard mismatches and edge cases: when assets exist but prompt for selected index is missing, render a small placeholder like “No prompt provided for this asset.” Ensure no index OOB exceptions by clamping _selectedAssetIndex to valid range.
//TODO Verify that JobList open-results and navigation remain intact. The new assets UI must not change the behavior for jobs without assets or with ImageResult/CodePlan/Review results. Build and run to ensure no analyzer errors.
