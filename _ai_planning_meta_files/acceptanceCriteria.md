The `test_driver/ai_shaper_driver.dart` file is created/updated in the project root.
-The `integration_test/helper/visual_check.dart` file is created/updated in the project root.
-The generated driver code imports `dart:convert` and implements the name splitting logic using `___META___` delimiter.
-The generated driver code correctly extracts metadata from the name and passes it as `args` in the `AI_SHAPER_SCREENSHOT` JSON output string.
-The `VisualCheck` class includes a `capture` method that takes a `name` and `reviewInstruction` and calls `binding.takeScreenshot` with the encoded name string.
-The file saving logic in the driver uses the clean name (without metadata suffix) to save the PNG file.
-QA execution flow runs without crashing when screenshots are taken using the new helper.