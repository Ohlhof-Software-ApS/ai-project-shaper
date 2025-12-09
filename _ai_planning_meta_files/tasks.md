Update `GeminiApiClient` to include a `predict` method that targets the `...:predict` endpoint for image generation models.

Implement the `createImage` method in `GeminiDataSource`. Use the user-specified model `gemini-3-pro-image-preview` and construct the standard JSON payload (`instances` with prompts, `parameters` with sample count).

Update `AiCodeAssistantPage._createImageGenerator` to use `AiSourceFactory.preferred()` instead of hardcoding `BlackForestDatasourceImpl`. This enables switching between Gemini, OpenAI, and falling back to Black Forest if necessary.