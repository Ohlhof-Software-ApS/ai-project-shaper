# QA Review & Test Plan

## Analysis

1.  **Existing Tests**: The input contains the `integration_test/helper/visual_check.dart` utility but lacks the actual integration test file (e.g., `app_test.dart`) to execute the required flow.
2.  **Implementation Context**: 
    -   **Entry Point**: `lib/main.dart` initializes the app.
    -   **UI Components**: `AiCodeAssistantPage` contains the `GrowingMultilineField` (input) and the 'Ask Generic Assistant' button.
    -   **Job List**: `JobList` renders `JobTile` widgets.
    -   **Visual Feedback**: `JobTile` uses `WorkingPreview` which loads `assets/working.gif` (matching the "dog working on a laptop" description) during the `running` state.
    -   **Results**: Tapping a successful job opens `JobResultViewer`.
3.  **Gap Analysis**: The specific end-to-end flow requested in the QA instructions is missing. A new integration test file is required.

## Test Strategy

-   **File**: Create `integration_test/app_test.dart`.
-   **Scope**: Strictly follow the QA instructions: Input text -> Visual Check -> Start Job -> Visual Check (Working state) -> Wait for completion -> Visual Check (Success state) -> Open Result -> Visual Check (Content).
-   **Visual Checks**: Utilize the existing `VisualCheck` helper with the `___META___` tunnel mechanism as found in the input snapshot.
-   **Timing**: Use explicit delays where requested (5s, 300ms) and dynamic polling for the async job completion.