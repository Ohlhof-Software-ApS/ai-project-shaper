The `CodeUpdateResult` class must have a `imageAssetAspectRatios` list property that is correctly serialized and deserialized.
-The JSON schema generated for AI requests (both OpenAI via `payloadProperties` and Gemini via `GeminiPayloads`) must include `imageAssetAspectRatios`.
-When the AI returns aspect ratios in `CodeUpdateResult`, `WorkflowOrchestrator` must correctly parse these strings into `ImageGenerationAspectRatio` enums.
-The `AiDataSource.createImage` method called within `WorkflowOrchestrator` must receive the correct aspect ratio.
-The `image_requests.json` generated in `filesToPersist` for `CodeUpdateResult` must include the aspect ratio for verification.