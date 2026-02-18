When a QA `visualReview` job completes, the job tile in the list should display a small thumbnail of the reviewed screenshot.
-Clicking on the `visualReview` job result should open the `JobResultViewer`.
-The `JobResultViewer` should list `screenshot.png` (or similar) in the file list on the left.
-Selecting `screenshot.png` in the viewer should display the actual image, not the base64 text string.
-The image should be zoomable (InteractiveViewer).
-When the result is saved to disk (auto-save or manual), the `screenshot.png` file should be a valid binary PNG file, not a text file containing base64.
-Other files (like `review_summary.md`) should still be saved and viewable as text/markdown.