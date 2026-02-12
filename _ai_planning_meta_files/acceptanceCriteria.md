The `ProjectConfig` correctly loads and saves `qaInstructions` from `.ai_shaper.json`.
-The `ScreenshotReviewResult` class correctly parses the AI JSON response containing `score`, `passed`, and `summary`.
-The `reviewTests` AI call generates valid tasks to add/update integration tests, specifically mentioning visual checks where appropriate.
-The `implementTests` AI call correctly generates Dart code for tests based on the tasks.
-The `QaWorkflowOrchestrator` successfully creates the `test_driver/ai_shaper_driver.dart` file if it doesn't exist.
-The Orchestrator successfully executes `flutter drive`, captures stdout, and detects the `AI_SHAPER_SCREENSHOT` tag.
-When a screenshot is detected, the system reads the image file, successfully calls the AI `reviewScreenshot` method, and stores the score/result.
-The final step generates a `qa_report_{timestamp}.md` file containing a summary of all test passes/failures and visual review scores.
-The UI allows triggering the QA flow and displays its progress in the job list.