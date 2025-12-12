# Applied tasks report

- Applied tasks: 3
- Created files: 1
  - lib/modules/code_assistant_page/utils/image_processing_helper.dart

## Details by file
- lib/modules/code_assistant_page/utils/image_processing_helper.dart
  - Create `lib/modules/code_assistant_page/utils/image_processing_helper.dart`. Implement `static Future<Uint8List> removeSolidBackground(Uint8List bytes)` inside a class `ImageProcessingHelper`. Use `package:image` to decode. Determine the background color from the pixel at (0,0). Iterate through all pixels; if a pixel's color matches the background color (within a small tolerance, e.g., 20), set its alpha channel to 0. Encode the result back to PNG and return the bytes. Ensure the function is static so it can be run via `compute`.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Update `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`. In the `_buildViewer` method, when `_isImageMode` is true, add an `IconButton` with `Icons.layers_clear` (tooltip 'Remove background') to the actions row in the AppBar (or the local toolbar row if present). Implement `_removeBackgroundForSelected()` method: check if the current image has a saved file path. If so, read the file, call `ImageProcessingHelper.removeSolidBackground` (via `compute`), and save the result to a new path with `_transparent` appended to the name (before extension). If successful, show a SnackBar.
- lib/modules/code_assistant_page/widgets/assets_image_viewer_page.dart
  - Update `lib/modules/code_assistant_page/widgets/assets_image_viewer_page.dart`. In `_singleViewer` (stack overlay) and `_smartViewerItem`, add a 'Remove Background' button (e.g. `FilledButton.tonalIcon` or `IconButton` depending on space) next to the 'Save As' button. Implement `_removeBackground(File src)`: read bytes, process via helper, save to `{basename}_transparent.png`, and show a SnackBar.
