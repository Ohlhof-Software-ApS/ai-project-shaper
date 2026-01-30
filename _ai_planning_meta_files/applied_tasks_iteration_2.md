# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Modify `_handleImageGenerations` in `WorkflowOrchestrator` to: 1. Return `Future<List<String>>` containing the absolute paths of successfully generated and copied images in `assets/generated_in_flow`. 2. Fix the indexing bug by associating each `GenerationJob` with its specific target `assetName` (e.g. using a Map or local struct) instead of relying on loop indices that might desynchronize if empty names are skipped. 3. Update `runAutoPlanCycle` to await this list, convert the paths to `ContextImage` objects, and append them to the `reviewContext` list *before* calling `onVisualReview` or `reviewImplementation`.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Update `GeminiPayloads` in `gemini_payloads.dart`: 1. Extract the image generation instruction text (currently in `continueCoding`) into a reusable constant or helper method. 2. Append this instruction text to the prompt instructions for `codeAllInOneGame` and `codeAllInOneWeb` to ensure the AI is aware of the image generation capability.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Update `CodingAiRequestsPayloads` in `coding_ai_requests_payloads.dart`: 1. Add the same image generation instruction text to the `instructions` of `CodeAllInOneGameRequestPayload`, `CodeAllInOneWebRequestPayload`, and `CodeAllInOneRequestPayload`.
