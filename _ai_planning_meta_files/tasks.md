Implement `removeSolidBackground` in `ImageProcessingHelper` using `package:image` to decode, process pixels (set alpha to 0 for bright backgrounds), and encode back to PNG.

In `AssetsImageViewerPage`, add an `IconButton` with `Icons.auto_fix_high` to both `_smartViewerItem` and `_singleViewer` methods. Implement `_removeBackground(File src)` to process the image using `ImageProcessingHelper`, save it as `_transparent.png`, and call `_loadImagesFor` to refresh.

In `JobResultViewer`, add an `IconButton` with `Icons.auto_fix_high` to the AppBar actions when `_isImageMode` is true. Implement `_removeBackgroundForSelected` to take the current image bytes, process them, resolve the file path (using `_savedFilePaths` or deriving from name), save the result, and show a SnackBar.