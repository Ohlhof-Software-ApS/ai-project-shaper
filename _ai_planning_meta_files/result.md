I have planned the implementation for the requested "Remove Background" feature.

### Plan

1.  **Implement `ImageProcessingHelper`**: I will create the `removeSolidBackground` method in `lib/modules/code_assistant_page/utils/image_processing_helper.dart` using the `image` package. This method will detect high-contrast (e.g., white) backgrounds and convert them to transparent pixels.
2.  **Update `AssetsImageViewerPage`**: I will add a "Remove BG" button (icon: `auto_fix_high`) to the image viewer. When clicked, it will process the file, save the result with a `_transparent.png` suffix in the same directory, and refresh the folder view.
3.  **Update `JobResultViewer`**: I will add a similar action button to the AppBar when viewing images. It will process the currently selected image and save it alongside the original file (if known) or in a default location, providing immediate feedback via a SnackBar.

### Correlating Comments
- `//TODO Implement ImageProcessingHelper.removeSolidBackground...` -> Implemented in `image_processing_helper.dart`.
- `//TODO Update AssetsImageViewerPage to add a "Remove BG" button...` -> Implemented in `assets_image_viewer_page.dart`.
- `//TODO Update JobResultViewer to include an IconButton...` -> Implemented in `job_result_viewer.dart`.
- `//PLAN add a button to job result viewer and asset viewer...` -> Addressed by the updates in both viewer widgets.