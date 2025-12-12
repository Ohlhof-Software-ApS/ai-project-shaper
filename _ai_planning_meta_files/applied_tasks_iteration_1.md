# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/image_processing_helper.dart
  - Implement `removeSolidBackground` in `ImageProcessingHelper` using `package:image` to decode, process pixels (set alpha to 0 for bright backgrounds), and encode back to PNG.
- lib/modules/code_assistant_page/widgets/assets_image_viewer_page.dart
  - In `AssetsImageViewerPage`, add an `IconButton` with `Icons.auto_fix_high` to both `_smartViewerItem` and `_singleViewer` methods. Implement `_removeBackground(File src)` to process the image using `ImageProcessingHelper`, save it as `_transparent.png`, and call `_loadImagesFor` to refresh.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - In `JobResultViewer`, add an `IconButton` with `Icons.auto_fix_high` to the AppBar actions when `_isImageMode` is true. Implement `_removeBackgroundForSelected` to take the current image bytes, process them, resolve the file path (using `_savedFilePaths` or deriving from name), save the result, and show a SnackBar.
