I have planned the implementation of the background removal feature.

### 1. Image Processing Utility
I will create a new utility class `ImageProcessingHelper` in `lib/modules/code_assistant_page/utils/image_processing_helper.dart`. This class will use the `image` package to process image bytes. It will detect the background color from the top-left pixel (assuming it's a solid background designed for transparency) and set the alpha of matching pixels to 0 within a small tolerance.

### 2. Job Result Viewer Integration
I will update `JobResultViewer` in `lib/modules/code_assistant_page/widgets/job_result_viewer.dart`.
- Add a 'Remove Background' button to the toolbar when in Image Mode.
- This button will invoke the helper using `compute` to avoid UI freezing.
- The result will be saved with the suffix `_transparent.png` alongside the original file.
- A SnackBar will confirm the location of the saved file.

### 3. Assets Viewer Integration
I will update `AssetsImageViewerPage` in `lib/modules/code_assistant_page/widgets/assets_image_viewer_page.dart`.
- Add a similar button to both the single viewer and smart viewer layouts.
- It will perform the same operation on the current file and save the result as a sibling file.