# Review Report

I have thoroughly reviewed the provided code files against the acceptance criteria.

## Acceptance Criteria Status

1.  **'Ask Generic Assistant' area has a 'Use Google Search' checkbox**: **Fully Met**.
    *   In `lib/modules/code_assistant_page/code_assistant_page.dart` (lines ~1307), a `Checkbox` labeled 'Use Google Search' is implemented within the `_AiCodeAssistantPageState` using a `ValueListenableBuilder` to ensure it only appears for the Gemini provider.
2.  **Request payload includes `tools` field with `google_search`**: **Fully Met**.
    *   In `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart` inside `genericPrompt`, the `tools` list is constructed as `[{'google_search': {}}]` when `useGoogleSearch` is true.
    *   `GeminiRequestPayload` correctly adds this to the JSON request body.
3.  **Final markdown includes 'Sources' section if grounded**: **Fully Met**.
    *   In `lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart`, the `genericPrompt` method parses `groundingMetadata` from the response `candidates`.
    *   It builds a markdown string of links and appends it to the `SimpleTextResult` content.
4.  **'Sources' section lists clickable links**: **Fully Met**.
    *   The parsing logic iterates `groundingChunks` and formats them as markdown links (`- [$title]($uri)`), which renders as clickable links in the result viewer.
5.  **Existing functionality remains unaffected**: **Fully Met**.
    *   The default value for `useGoogleSearch` is `false`. When unchecked, `tools` is `null`, and the payload logic omits the field, preserving original behavior.
6.  **Code compiles in `OpenAiDataSource` and `BlackForestDatasourceImpl`**: **Fully Met**.
    *   Both classes implement the updated `genericPrompt` signature (adding the named argument `useGoogleSearch`), ensuring the interface `AiDataSource` is correctly implemented.

The implementation provided in the input string already covers all requirements.