# ai_project_shaper

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
//TODO Write a short README with usage notes: default models, how structured output is configured, and a note that the UI still defaults to OpenAI/BlackForest; include a snippet showing how to switch AiCodeAssistantPage generators to GeminiDataSource for testing.
//TODO Add README.md under gemini_data_source_impl/ explaining: - Default text model: models/gemini-1.5-pro-latest (and how to override via the GeminiDataSource constructor). - How structured output is achieved with generation_config.response_mime_type=application/json and response_schema built from our JsonPropery classes. - A short snippet showing how to switch AiCodeAssistantPage to Gemini for local testing, e.g. replace OpenAiDataSource(...) with GeminiDataSource(apiKey: kGeminiApiKey) inside the static generator methods or pass a GeminiDataSource instance when wiring your page. - Mention that image generation is intentionally unimplemented here and BlackForestDatasourceImpl is the default image generator in this app.
//TODO Create README.md under gemini_data_source_impl/ documenting: (a) the default text model (gemini-1.5-pro-latest), (b) how structured output is achieved via generation_config.response_mime_type and response_schema built from JsonPropery classes, and (c) a short snippet showing how to temporarily switch AiCodeAssistantPage generators to use GeminiDataSource for local testing (e.g., replacing OpenAiDataSource(apiKey: kOpenAiApiKey) with GeminiDataSource(apiKey: kGeminiApiKey) in the static generator methods).
//TODO Create documentation README.md in gemini_data_source_impl/ that covers: 1) Default text model used (models/gemini-1.5-pro-latest) and the v1beta endpoint models/{model}:generateContent; 2) How structured output is guaranteed (generation_config.response_mime_type=application/json and response_schema built from the shared JsonPropery classes, including commit_message) and how GeminiApiClient parses candidates[].content.parts[].text as strict JSON; 3) Error handling and timeouts (30s default, 401/429/400 mapped to Unauthorized/RateLimit/BadRequest, others to UnexpectedResponse); 4) How to locally flip AiCodeAssistantPage to Gemini for testing by replacing the OpenAI data source creation in the static generators with GeminiDataSource(apiKey: kGeminiApiKey), including a minimal code snippet; 5) Notes about image rating (inline image part + text part) and the UnimplementedError for text-to-image (use BlackForestDatasourceImpl by default); 6) Quick test checklist to run a Plan and Evaluate job and an Image rating job and verify non-empty outputs and on-disk files.
