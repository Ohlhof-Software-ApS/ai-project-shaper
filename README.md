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
