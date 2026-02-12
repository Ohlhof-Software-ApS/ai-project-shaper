# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Modify `QaWorkflowOrchestrator` to generate the `test_driver/ai_shaper_driver.dart` content dynamically. 1. Change `_aiShaperDriverContent` from a const String to a method `_generateDriverContent(String sessionTimestamp)`. 2. In `runQaFlow`, generate a `sessionTimestamp` (e.g. `yyyyMMddHHmmss`) at the start. 3. Pass this timestamp to `_ensureTestDriverExists` and use it to generate the driver content so that screenshots are saved to `screenshots/qa_$sessionTimestamp`. 4. Ensure `_runTestsAndReviewScreenshots` knows this path logic or relies entirely on the path printed by the driver (which is already the case, but the driver needs to write to the correct folder).
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Update `GeminiPayloads.implementTests` instructions. 1. Remove the instruction that tells the AI to explicitly write `print('AI_SHAPER_SCREENSHOT:...')` code statements in the test files. 2. Instead, instruct the AI to perform visual checks by calling `binding.takeScreenshot('screenshot_name', {'description': 'Expected visual state description...'})`. 3. Explain that the test driver handles the actual file saving and logging based on this call.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
  - Update `SimpleTextResult` to allow the AI to specify the filename. 1. In `payloadProperties()`, add `StringPropery('fileName', maxLength: 255)`. 2. In `fromJson`, read `json['fileName']` and use it if present; fallback to `'answer.md'` only if missing.
