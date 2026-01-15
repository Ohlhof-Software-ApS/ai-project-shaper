# Applied tasks report

- Applied tasks: 2
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Refactor `_addContextImages`: Remove the logic that reads the file bytes and performs `base64Encode`. The `ContextImage` objects should be initialized with `base64: null`. Keep the logic that derives `mimeType` from the file extension and the check for file existence to filter invalid selections early.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Refactor `_buildContextParts` to be an `async` method returning `Future<List<Map<String, dynamic>>>`. Inside the loop, check if `img.base64` is null. If it is, attempt to read the file from `img.path` using `File(img.path).readAsBytes()`, convert it to base64, and use it. Wrap the file reading in a `try-catch` block to handle `FileSystemException` gracefully (e.g., if the file was deleted); if an error occurs, skip that image or log it, but do not throw. Update all methods in `GeminiDataSource` (e.g., `continueCode`, `codeFunctionality`, `rateInput`, etc.) to `await _buildContextParts(...)` before constructing the payload. Add necessary imports (`dart:io`, `dart:convert`).
