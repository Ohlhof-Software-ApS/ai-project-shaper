# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/image_processing_helper.dart
  - Create `lib/modules/code_assistant_page/utils/image_processing_helper.dart` and implement the static method `removeSolidBackground` which takes `Uint8List`, decodes it using `package:image`, iterates over pixels to find high-contrast colors (default white threshold > 240), sets their alpha to 0, and returns the re-encoded PNG bytes.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - In `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`, add a private method `_removeBackgroundForSelected()` that uses `ImageProcessingHelper` to process the currently selected image bytes. Save the result to a file with the suffix `_transparent.png` in the same directory as the original saved file (if available) or in `assets/saved`. Add an `IconButton` (icon: `Icons.layers_clear`, tooltip: 'Remove background') to the `AppBar` actions when `_isImageMode` is true.
- lib/modules/code_assistant_page/widgets/assets_image_viewer_page.dart
  - In `lib/modules/code_assistant_page/widgets/assets_image_viewer_page.dart`, implement `_removeBackground(File src)` which reads the file, processes it via `ImageProcessingHelper`, and saves it as `[filename]_transparent.png` in the same folder. Add a `FilledButton.tonalIcon` (icon: `Icons.layers_clear`, label: 'Remove BG') to the overlay stack in both `_smartViewerItem` and `_singleViewer`.
