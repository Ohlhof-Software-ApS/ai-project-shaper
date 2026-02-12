# Applied tasks report

- Applied tasks: 8
- Created files: 1
  - lib/modules/code_assistant_page/ai_assistant/open_ai_impl/qa_ai_requests_payloads.dart

## Details by file
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart
  - Update `StringPropery` constructor to accept a named argument `bool required = true` and pass it to the super constructor.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart
  - Modify `_createRequiredPropertiesList` to iterate through `properties` and only add `property.name` to the list if `property.required` is true.
  - Export `qa_ai_requests_payloads.dart`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
  - Modify `_buildResponseSchema` to filter the `required` list, including property names only if `p.required` is true (commit_message remains required).
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/simple_text_result.dart
  - 1. Modify `payloadProperties` to accept an optional named argument `bool fileNameRequired = false`. Add `StringPropery('fileName', maxLength: 255, required: fileNameRequired)` to the returned list. 2. Update `fromJson` to check for `json['fileName']`. If present and not empty, use it; otherwise fallback to 'answer.md'.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Update `summarizeQa` to call `SimpleTextResult.payloadProperties(fileNameRequired: true)`. This forces the AI to provide the requested timestamped filename.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/qa_ai_requests_payloads.dart
  - Create a new file `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/qa_ai_requests_payloads.dart`. Implement the following classes extending `OpenAiRequestPayload` (refer to `GeminiPayloads` for instructions/properties): - `ReviewTestsRequestPayload`: inputs `input` (code context) and `qaInstructions`. - `ImplementTestsRequestPayload`: input `input` (plan/snapshot). - `ReviewScreenshotRequestPayload`: inputs `imageBase64` (handled via `images` list construction similar to RateImage) and `contextArgs`. - `SummarizeQaRequestPayload`: input `executionLog`, properties `SimpleTextResult.payloadProperties(fileNameRequired: true)`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Implement the missing QA methods (`reviewTests`, `implementTests`, `reviewScreenshot`, `summarizeQa`) using the newly created request payloads. For `reviewScreenshot`, construct the image parts similar to `rateImage`.
