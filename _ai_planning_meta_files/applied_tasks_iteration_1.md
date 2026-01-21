# Applied tasks report

- Applied tasks: 8
- Created files: 1
  - lib/modules/code_assistant_page/ai_assistant/open_ai_impl/edit_image_request_payload.dart

## Details by file
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/edit_image_request_payload.dart
  - Create `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/edit_image_request_payload.dart`. Implement `EditImageRequestPayload` implementing `BaseRequestPayload`. Set endpoint to `https://api.openai.com/v1/images/edits`. Include properties `prompt`, `n`, `size`, `background`, and `image`. The `image` property should be a list of maps structured as `{'type': 'input_image', 'image_url': 'data:image/png;base64,...'}` derived from the passed `contextImages`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart
  - Modify `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart`. Add `List<ContextImage> contextImages` to the constructor. Update `toJson` to build the `content` list dynamically: iterate over `contextImages` to add `input_image` objects (using base64 data URLs) before adding the `input_text` object.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Update `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart`. Update constructors for `ContinueCodingRequestPayload`, `CodeAllInOneGameRequestPayload`, `CodeAllInOneWebRequestPayload`, `EvaluateCurrentStateRequestPayload`, `CreateImplementationPlanRequestPayload`, and `ReviewImplementationRequestPayload` to accept `List<ContextImage>? contextImages` and pass it to the `super` constructor.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart
  - Update `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart`. Update constructors for `RateInputRequestPayload`, `CodeFrontendMockRequestPayload`, `CodeUiInOneFileRequestPayload`, `CodeFunctionalityInOneFileRequestPayload`, `OptimizeFileGameOnlyRequestPayload`, `CraftNewFeatureLogicRequestPayload`, `ImplementFunctionalityRequestPayload`, `CodeAllInOneRequestPayload`, `RefactorCodeRequestPayload`, `CreateSummaryRequestPayload`, `SearchInspirationRequestPayload`, and `GenericPromptRequestPayload` to accept `List<ContextImage>? contextImages` and pass it to `super`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart
  - Update `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/bf_artwork_prompt_request_payload.dart`. Update `CreateBfArtworkPromptRequestPayload` constructor to accept `contextImages` and pass to `super`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart
  - Update `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/imagine_artwork_request_payload.dart`. Update `ImagineArtworkRequestPayload` constructor to accept `contextImages` and pass to `super`.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/rate_image_request_payload.dart
  - Update `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/rate_image_request_payload.dart`. Update `RateImageRequestPayload` to accept `List<ContextImage>? contextImages`. Update `toJson` to include these context images in the content array alongside the main image to be rated.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Modify `lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart`. Implement a helper method `_ensureContextImagesLoaded` that iterates through the list, reads file bytes for any image missing `base64` data, and populates it. Update all interface methods (`rateInput`, `createSummary`, `searchForInspiration`, `codeUi`, `codeFunctionality`, `askForRefactoring`, `continueCode`, `codeAllInOne`, `codeAllInOneGame`, `codeAllInOneWeb`, `evaluateCode`, `planImplementation`, `reviewImplementation`, `rateImage`, `createArtworkPrompt`, `imagineArtwork`, `genericPrompt`) to await this helper and then pass the loaded `contextImages` to their respective payloads. Update `createImage` to check if `contextImages` is not empty; if so, await loading and use `EditImageRequestPayload`, otherwise use `ImageRequestPayload`.
