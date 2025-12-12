# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/image_processing_helper.dart
  - Implement `ImageProcessingHelper.removeSolidBackground` using `package:image` to scan pixel data and remove the background color detected at (0,0) with a tolerance.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Update `JobResultViewer` to include an `IconButton` (icon: `auto_fix_high` or `wallpaper`) in the AppBar when `_isImageMode` is active. Implement `_removeBackgroundForSelected` to invoke the helper and save the result as `filename_transparent.png`.
- lib/modules/code_assistant_page/widgets/assets_image_viewer_page.dart
  - Update `AssetsImageViewerPage` to add a "Remove BG" button (icon: `auto_fix_high`) in `_smartViewerItem` and `_singleViewer`. Implement `_removeBackground` to process the file and refresh the folder list.
