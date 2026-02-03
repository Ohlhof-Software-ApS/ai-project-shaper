I have updated the system to support aspect ratio selection for AI-generated images within the code generation workflow. 

### Changes

1.  **`CodeUpdateResult` (and Persistence)**:
    *   Added `imageAssetAspectRatios` (List<String>) property to `CodeUpdateResult`.
    *   Updated `fromJson`, `toJson`, and `filesToPersist` to handle this new property. The `image_requests.json` file now includes the requested aspect ratio for debugging.
    *   Updated `payloadProperties` to include `imageAssetAspectRatios` in the JSON schema sent to the AI.

2.  **AI Payloads**:
    *   Updated `GeminiPayloads` to include `imageAssetAspectRatios` in the expected output schema.
    *   (Note: `OpenAiRequestPayload` uses `CodeUpdateResult.payloadProperties()`, so it automatically inherits the change).

3.  **`WorkflowOrchestrator`**:
    *   Updated `_handleImageGenerations` to parse the aspect ratio string (square, portrait, landscape) from the result.
    *   Passes the parsed `ImageGenerationAspectRatio` enum to the `AiDataSource.createImage` method during the parallel image generation phase.

4.  **`BlackForestDatasourceImpl`**:
    *   Updated the `createImage` method signature to match the `AiDataSource` interface (accepting optional `aspectRatio`). Currently, it accepts the parameter to satisfy the interface contract but implementation specifics for Flux aspect ratios were not requested beyond the signature fix to allow compilation/polymorphism.

### Usage
The AI can now output `imageAssetAspectRatios`: ["landscape", "square", "portrait"] alongside asset names and prompts. The system will respect these ratios when generating the placeholder assets.