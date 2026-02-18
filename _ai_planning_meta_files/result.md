## QA Review Findings

1.  **Existing Tests**: The `integration_test` directory currently only contains `helper/visual_check.dart`. There are no actual test files implementing the application flows.
2.  **Missing Coverage**: The entire 'Generic Assistant' flow described in the QA Instructions is missing.
3.  **Visual Verification**: The `VisualCheck` class is available and ready for use, but not yet utilized since there are no tests.

## Plan

Create a new integration test file `integration_test/app_test.dart` to strictly implement the requested QA flow. This test will:
-   Initialize the app.
-   Enter the specific query about AI.
-   Perform the required visual checks at the specified intervals.
-   Interact with the 'Ask Generic Assistant' button.
-   Wait for the async job to complete (polling for the success state in the UI).
-   Navigate to the result viewer and perform a final visual check.