# Applied tasks report

- Applied tasks: 6
- Created files: 4
  - lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart
  - lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
  - lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_image_payloads.dart

## Details by file
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart
  - Create GeminiApiClient with generateContent and (optional) imagegeneration endpoints. Implement POST with key support (x-goog-api-key header and ?key= param), timeouts, and error mapping to AiApiException. Implement a helper to extract the first JSON object from candidates[].content.parts[].text, and an image downloader for imagegeneration if used.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_request_payload.dart
  - Create GeminiRequestPayload base that mirrors OpenAI abstraction but produces Gemini request shape: contents (user parts), optional images via inline_data, and generation_config with response_mime_type = application/json and response_schema assembled from existing JsonPropery types. Expose toJson().
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Implement gemini_payloads.dart with concrete payload builders per feature: (1) ContinueCodingPayload, (2) CodeAllInOneGamePayload, (3) CodeAllInOneWebPayload, (4) EvaluateCurrentStatePayload, (5) CreateImplementationPlanPayload, (6) ReviewImplementationPayload, (7) CodeUiInOneFilePayload, (8) CodeFunctionalityInOneFilePayload, (9) ImagineArtworkPayload, (10) CreateBfArtworkPromptPayload. Use the same instruction strings as in open_ai_impl payloads but adapted for Gemini (include commit_message field in response_schema).
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_image_payloads.dart
  - Implement gemini_image_payloads.dart: (1) RateImagePayload that accepts base64 and requirements and constructs a multimodal request (inline image + text) with structured JSON schema defined by ImageRatingResult.payloadProperties(). (2) Optional ImageGenerationPayload for text-to-image (if using models/imagegeneration:generateImage), mapping prompt plus background fields; return bytes list suitable for ImageResult.fromBase64List or direct bytes list.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Implement GeminiDataSource methods to parity-match AiDataSource using GeminiApiClient + payloads. For each method, build payload, post, extract first JSON, and construct the corresponding *Result (CodeResult, CodeUpdateResult, CodePlanResult, CodeEvaluationResult, ImageRatingResult, ArtworkPromptResult, ArtworkDescriptionResult). For createImage/createImageFromImage/updateImage: wire to optional imagegeneration endpoint; otherwise throw UnimplementedError with a clear message that BlackForest is the default for images. Use ProjectConfigProvider.currentAdditional like OpenAI.
- README.md
  - Write a short README with usage notes: default models, how structured output is configured, and a note that the UI still defaults to OpenAI/BlackForest; include a snippet showing how to switch AiCodeAssistantPage generators to GeminiDataSource for testing.
