# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/ai_assistant/ai_source_factory.dart
  - Update `AiSourceFactory` to include a separate preference for image generation. 1. Add a static field `_imagePreferred` and a `ValueNotifier<AiProvider> imageProviderNotifier` initialized with a default. 2. Implement `preferredImageGenerator()` which returns an `AiDataSource` based on `_imagePreferred` (defaulting to the general effective provider logic if not explicitly set). 3. Implement `setImagePreferredProvider(AiProvider provider)` to update the preference.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Update `AiCodeAssistantPage` UI and Logic: 1. **UI:** Add a `PopupMenuButton` or `DropdownButton` in the Artwork Pipeline section (above the 'Run Artwork Pipeline' button) to select the Image Generation AI Provider. It should listen to `AiSourceFactory.imageProviderNotifier`. Display a label like "Image Gen AI: [Provider]". 2. **Logic:** Update `_createImageGenerator` to call `AiSourceFactory.preferredImageGenerator()` instead of `preferred()`. 3. **Pipeline:** In `_runArtworkPipeline`, ensure the `JobType.imageCreate` sub-jobs use `AiSourceFactory.preferredImageGenerator()`.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Refactor `WorkflowOrchestrator` for sequential image handling and FVM support: 1. **Sequential Images:** Rewrite `_handleImageGenerations`. Iterate through `imageAssetNames`. For each asset: - Start the generation job. - Wait for completion. - If status is NOT success, wait 3 seconds and retry (create a new job for the same prompt/asset). Repeat up to 5 attempts total. If it fails 5 times, log/print error and proceed to next asset. - Ensure the generator used in this method calls `AiSourceFactory.preferredImageGenerator().createImage(...)`. 2. **Pub Get:** Move the `_runFlutterPubGet` call out of the `while` loop in `runAutoPlanCycle`. It should execute `finally` or at the very end of the method, ensuring it runs once. 3. **FVM:** Update `_runFlutterPubGet` to check for `Directory('$root/.fvm').exists()`. If true, run `fvm flutter pub get`. Else run `flutter pub get`.
