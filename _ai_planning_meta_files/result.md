## Plan for Visual Review Enhancements

I have investigated the requirements to add a preview image for `visualReview` jobs in the job list and to display the screenshot in the result viewer.

### Findings & Design
1.  **Job Tile Preview**: `JobTile` currently supports previews for `ImageResult`. I will extend this to support `ScreenshotReviewResult`. This result type will need to carry the original image data (base64) which was used for the review.
2.  **Screenshot in Result**: `ScreenshotReviewResult` currently only holds the text summary and score. I will add an `originalImageBase64` field to it. The `AiDataSource` implementations (`GeminiDataSource`, `OpenAiDataSource`) will be updated to inject the input image into the result object upon successful generation.
3.  **Persistence**: `ScreenshotReviewResult` needs to save this image properly. I will include the image in `filesToPersist` (as a base64 string) so the `JobResultViewer` can access it easily via the file list. To ensure correct disk saving (as a binary `.png` rather than a base64 text file), I will override `saveToDisk` in `ScreenshotReviewResult` to handle the `.png` file specially.
4.  **Viewer**: `JobResultViewer` will be updated to detect image files (like `.png`) in the file list and render them using `Image.memory` (decoding the base64 content) instead of showing text.

### Implementation Steps
1.  **Modify `ScreenshotReviewResult`**: Add `originalImageBase64` field, `copyWith` method, and update `filesToPersist` to include `screenshot.png`. Override `saveToDisk` to write the image as binary.
2.  **Update Data Sources**: In `GeminiDataSource` and `OpenAiDataSource`, update `reviewScreenshot` to populate the `originalImageBase64` field in the returned result.
3.  **Update `JobTile`**: Add logic to check for `ScreenshotReviewResult` and display a thumbnail if the image data is present.
4.  **Update `JobResultViewer`**: Add logic in `_buildViewer` to check for image extensions and render the image from the base64 string content.
5.  **Fix `BlackForestDatasourceImpl`**: Ensure it has the correct method signature for `reviewScreenshot` (even if unimplemented) to match the interface changes.