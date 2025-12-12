I have planned the implementation of the "Remove Background" feature for images in the result viewer and assets viewer.

### Implementation Plan

1.  **Image Processing Helper**: Create `lib/modules/code_assistant_page/utils/image_processing_helper.dart` with the logic to detect and remove solid high-contrast backgrounds (like white) using the `image` package, as outlined in the plan.
2.  **Job Result Viewer**: Update `JobResultViewer` to include a "Remove Background" button in the app bar when viewing images. This will process the current image and save it with a `_transparent` suffix alongside the original file.
3.  **Assets Viewer**: Update `AssetsImageViewerPage` to include a "Remove Background" button in both the single-image viewer and the smart viewer group items. This will process the selected file and save the transparent version in the same directory.