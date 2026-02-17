# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Update `_ensureTestDriverExists` method to generate and save two files instead of one: 1) `test_driver/ai_shaper_driver.dart` and 2) `integration_test/helper/visual_check.dart`. Use `CodeUpdateResult` to return multiple files in the job generator. Ensure the job title reflects this infrastructure setup.
  - Implement `_generateVisualCheckContent` method that returns the source code for the `VisualCheck` class. This class must encode `reviewInstruction` into a JSON string and append it to the screenshot name with the `___META___` delimiter.
  - Update `_generateDriverContent` method to produce the new driver logic. The driver must: 1) Check for `___META___` in the incoming `name` parameter. 2) Split the string to get the clean filename and the JSON metadata. 3) Decode the JSON and merge it into `finalArgs`. 4) Use `finalName` for file saving. 5) Include `finalArgs` (containing the review instructions) in the `AI_SHAPER_SCREENSHOT` print payload.
