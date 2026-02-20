# Applied tasks report

- Applied tasks: 4
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Update `kImageGenerationInstructions` constant to instruct the AI to use the `imageAssets` object array (with properties `name`, `prompt`, `aspectRatio`) instead of parallel arrays (`imagePrompts`, `imageAssetNames`). Update the instructions in `ContinueCodingRequestPayload`, `CodeAllInOneGameRequestPayload`, `CodeAllInOneWebRequestPayload`, `CodeAllInOneRequestPayload`, and `RefactorCodeRequestPayload` to instruct the AI to output code into the `files` object array (properties `fileName`, `code`) instead of `code` and `fileNames` arrays.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Refactor `_handleImageGenerations` method. Replace references to `result.imageAssetNames`, `result.imagePrompts`, and `result.imageAssetAspectRatios` with iteration over `result.imageAssets`. Access `asset.name`, `asset.prompt`, and `asset.aspectRatio` from the objects.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Refactor `_refreshFromJob` method. When handling `CodeUpdateResult`, populate `_assetNames` and `_assetPrompts` by mapping from `res.imageAssets` (e.g. `res.imageAssets.map((a) => a.name).toList()`) instead of accessing the removed `imageAssetNames` and `imagePrompts` properties.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/qa_ai_requests_payloads.dart
  - Update `ImplementTestsRequestPayload` instructions to align with the new `CodeUpdateResult` structure. Ensure it instructs to output to the `files` array and `imageAssets` array (via the updated `kImageGenerationInstructions`).
