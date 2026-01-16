I have addressed the plan to upgrade the visual review dialog. It now accepts the current context images as input, allows the user to modify them (add/remove/edit description) within the dialog using `ContextImagesSelector`, and returns the updated list for the review step. 

### Changes
- **ContextImage**: Added a `copyWith` method to support creating modified copies of context images.
- **VisualReviewDialog**: 
  - Updated to accept `initialImages`.
  - Initializes state with deep copies of input images.
  - Enforces the 5-image limit when adding new images.
  - Uses `ContextImagesSelector` to display and manage the list.
  - Returns `null` on cancel (keeping original context) or the modified list on continue.
- **WorkflowOrchestrator**: Updated `runAutoPlanCycle` to pass the current `reviewContext` to `onVisualReview` and replace the context with the result if provided.
- **GlobalJobStarter**: Updated `runPlanWorkflowAuto` signature to support passing current images to the callback.
- **AiCodeAssistantPage**: Updated `_onVisualReviewRequest` to forward current images to the dialog.