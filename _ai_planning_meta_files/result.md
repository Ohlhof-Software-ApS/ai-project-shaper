I have planned the implementation of the "Context Images" feature for AI data source calls, specifically targeting Gemini's multimodal capabilities while keeping the architecture extensible.

### Plan Overview
1.  **Data Model**: Create `ContextImage` to hold the file path and user-provided description.
2.  **Abstract Interface**: Update `AiDataSource` methods to accept an optional `List<ContextImage>`. This ensures the context is available to all providers, even if ignored by some.
3.  **UI Updates**: 
    *   Modify `AiCodeAssistantPage` to manage the state of selected context images.
    *   Add a UI section (using `EditorFilePickerButton`) to select images, display thumbnails, edit descriptions, and remove items.
    *   Update the job starter logic to pass these images to the generators.
4.  **Gemini Implementation**:
    *   Update `GeminiRequestPayload` to correctly include `extraParts` in the JSON output, prepending them to the user prompt.
    *   In `GeminiDataSource`, implement a helper to read the image files, convert them to base64, and construct the specific JSON structure (`{text: ...}, {inlineData: ...}`) required by the API.
    *   Apply logic to limit to 5 images per call.
5.  **Other Providers**: Update `OpenAiDataSource` and `BlackForestDatasourceImpl` to match the new interface signatures, simply ignoring the extra parameter for now.

This approach ensures a clean integration into the existing job workflow.