# QA Workflow Implementation Review

## 1. File Creation
- **Criteria:** `test_driver/ai_shaper_driver.dart` and `integration_test/helper/visual_check.dart` are created/updated.
- **Status:** **Met**.
- **Evidence:** The `QaWorkflowOrchestrator` class in `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart` includes the `_ensureTestDriverExists` method. This method uses `_generateDriverContent` and `_generateVisualCheckContent` to generate the code and schedules a `CodeUpdateResult` job to persist these files at the specified paths.

## 2. Driver Code Logic
- **Criteria:** Driver imports `dart:convert`, implements splitting using `___META___`, extracts metadata into `args`, and prints `AI_SHAPER_SCREENSHOT` JSON.
- **Status:** **Met**.
- **Evidence:** The `_generateDriverContent` method generates code that:
  - Imports `dart:convert`.
  - Defines `const delimiter = '___META___';`.
  - Splits the screenshot name on the delimiter.
  - Decodes the JSON part and merges it into `finalArgs`.
  - Prints `AI_SHAPER_SCREENSHOT:${jsonEncode(payload)}` where payload contains the restored `args`.

## 3. VisualCheck Helper Logic
- **Criteria:** `VisualCheck.capture` takes `name` and `reviewInstruction`, encodes metadata, and calls `binding.takeScreenshot` with the encoded name.
- **Status:** **Met**.
- **Evidence:** The `_generateVisualCheckContent` method generates a `VisualCheck` class where:
  - `capture` accepts `required String reviewInstruction`.
  - A JSON payload is constructed and encoded.
  - `tunnelName` is constructed as `$name$_delimiter$encodedPayload`.
  - `binding.takeScreenshot(tunnelName)` is called (without the args parameter, preventing crashes).

## 4. File Saving Logic
- **Criteria:** Driver saves the PNG using the clean name (without metadata).
- **Status:** **Met**.
- **Evidence:** Inside `_generateDriverContent`, the code extracts `finalName = parts.first` (stripping the metadata suffix) and uses `$finalName.png` to write the file to disk.

## 5. Execution Flow
- **Criteria:** QA execution flow runs without crashing when screenshots are taken.
- **Status:** **Met**.
- **Evidence:** The implementation explicitly avoids passing the `args` map to `binding.takeScreenshot` in the helper class, which is the known cause for crashes on some platforms/driver versions. Instead, it tunnels the data via the name string, which is handled robustly by the custom driver logic.

All acceptance criteria are fully met by the implementation in `QaWorkflowOrchestrator`.