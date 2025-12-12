## Background Removal Implementation

I have implemented the requested background removal feature targeting solid high-contrast backgrounds (like white, pink, green) used for transparency. 

### Changes

1.  **`ImageProcessingHelper`**: Implemented `removeSolidBackground` in `lib/modules/code_assistant_page/utils/image_processing_helper.dart`. It uses `package:image` to decode the image, detect the background color from the top-left pixel (as a heuristic for solid backgrounds), and sets matching pixels to transparent.
2.  **`JobResultViewer`**: Added a "Remove solid background" button to the AppBar when viewing images. This action processes the currently selected image and saves it with a `_transparent` suffix in the same directory (if the file path is known).
3.  **`AssetsImageViewerPage`**: Added a "Remove BG" button to both the single and smart image viewers. This action processes the viewed file, saves the transparent version in the same folder, and refreshes the folder view to show the new file.

This implementation allows you to quickly clean up generated assets directly within the viewer tools.