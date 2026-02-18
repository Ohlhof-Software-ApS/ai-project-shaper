Create a new integration test file. 

**Setup:**
- Import `package:integration_test/integration_test.dart`, `package:flutter_test/flutter_test.dart`, `package:flutter/material.dart`, the main app entry point, and the `helper/visual_check.dart`.
- In the `main` function, ensure `IntegrationTestWidgetsFlutterBinding` is initialized and instantiate `VisualCheck`.

**Test Case: 'QA Flow: Generic Assistant'**
1.  **Start App**: Call the app's `main()` function and `await tester.pumpAndSettle()`.
2.  **Input Text**: 
    - Find the `TextField` (likely inside `GrowingMultilineField`).
    - Enter the text: 'Explain how AI works in detail for a general (non ai) software engineer audience'.
    - `await tester.pump()` to reflect changes.
3.  **Visual Check 1**: Call `visualCheck.capture('01_text_entered', reviewInstruction: 'Verify the text "Explain how AI works..." is correctly displayed in the main text input field.')`.
4.  **Wait**: `await tester.pump(const Duration(seconds: 5));` (Wait 5 seconds as instructed).
5.  **Trigger Action**:
    - Find the button with text 'Ask Generic Assistant'.
    - Tap it.
    - `await tester.pump()`.
6.  **Wait & Check Job Start**:
    - `await tester.pump(const Duration(milliseconds: 300));`.
    - **Visual Check 2**: Call `visualCheck.capture('02_job_started', reviewInstruction: 'Verify a new job tile appeared in the list. It should display a "Working..." state, potentially showing a dog working on a laptop animation/image.')`.
7.  **Wait for Completion**:
    - Implement a polling loop (e.g., using `tester.pump(const Duration(seconds: 1))` inside a `while` loop with a reasonable timeout like 60-90 seconds).
    - Wait until the job tile shows a success state (icon `Icons.check_circle`) or the 'Working...' indicator disappears.
8.  **Visual Check 3**: Call `visualCheck.capture('03_job_finished', reviewInstruction: 'Verify the job tile now indicates success (e.g., green checkmark) and is no longer in a loading state.')`.
9.  **View Results**:
    - Tap the finished job tile.
    - `await tester.pumpAndSettle()` to wait for navigation to `JobResultViewer`.
10. **Visual Check 4**: Call `visualCheck.capture('04_result_viewer', reviewInstruction: 'Verify the Result Viewer page is open and displays markdown text content that appears to answer the question about how AI works.')`.