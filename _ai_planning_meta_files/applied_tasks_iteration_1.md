# Applied tasks report

- Applied tasks: 6
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Add a boolean state variable `_useGoogleSearch` (default false) to `_AiCodeAssistantPageState`. Add a Checkbox labeled "Use Google Search" (only enabled if provider is Gemini, but can be just a checkbox for now) next to the "Grant access to project" checkbox in the UI. Update the "Ask Generic Assistant" button's `onPressed` handler to use an `overrideGenerator` for `_startJob`. In this generator, call `ds.genericPrompt` passing the `_useGoogleSearch` flag along with the prompt and context images.
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Update the `genericPrompt` method signature in the `AiDataSource` abstract class to include a named parameter `bool useGoogleSearch = false`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
  - Update `GeminiRequestPayload` to include an optional `List<Map<String, dynamic>>? tools` field. Update the `toJson` method to include the `tools` field in the returned map if it is not null or empty. The structure should be at the top level of the payload, alongside `contents` and `generationConfig`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Update `GeminiDataSource.genericPrompt` to handle `useGoogleSearch`. If true, create a tool list: `[{'google_search': {}}]` and pass it to `GeminiRequestPayload`. After receiving the response, parse `groundingMetadata` from the first candidate (`resp['candidates'][0]['groundingMetadata']`). If metadata exists and contains `groundingChunks`, iterate through them to build a markdown list of sources (using `web.title` and `web.uri`). Append this "## Sources" section to the `content` of the extracted `SimpleTextResult` JSON before returning.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Update `OpenAiDataSource.genericPrompt` to accept the `useGoogleSearch` parameter but ignore it in the implementation (pass defaults).
- lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_ds_impl.dart
  - Update `BlackForestDatasourceImpl.genericPrompt` to accept the `useGoogleSearch` parameter (it throws UnimplementedError, so just update signature).
