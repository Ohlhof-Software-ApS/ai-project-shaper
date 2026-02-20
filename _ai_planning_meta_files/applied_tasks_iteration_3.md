# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Update RefactorCodeRequestPayload instructions to include '$kImageGenerationInstructions' at the end of the string, ensuring the AI knows how to request image assets during refactoring if needed.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart
  - Update RefactorCodeRequestPayload instructions to say: 'Output the code and fileName for each class in the "files" object array result property. Each entry must contain the "fileName" and the full "code" content.' instead of 'Return only the created/updated files in classes + fileNames.'.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Update GeminiPayloads.implementTests instructions string. Change the sentence 'Output the full code for the test files you changed or added in the "code" propery and the corresponding file names in "fileNames".' to 'Output the code and fileName for each class in the "files" object array result property. Each entry must contain the "fileName" and the full "code" content.'.
