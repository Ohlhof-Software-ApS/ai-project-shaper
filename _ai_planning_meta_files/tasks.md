Update `CodeUpdateResult` to include `imageAssetNames` and `imagePrompts` fields, update `fromJson`, `toJson` and `filesToPersist` to include these fields (persisting them as `image_requests.json`).

Update `GeminiPayloads._codeUpdateProperties` to include `imageAssetNames` and `imagePrompts` in the JSON schema sent to Gemini.

Update `WorkflowOrchestrator.runAutoPlanCycle` to inspect `CodeUpdateResult` for image requests. If found, start parallel image generation jobs using `OpenAiDataSource`, wait for completion, and copy generated images to `assets/generated_in_flow/`. Also check for `pubspec.yaml` and run `flutter pub get` if present.