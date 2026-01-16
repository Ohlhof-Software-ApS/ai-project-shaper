Add `copyWith` method to `ContextImage` class.

Update `VisualReviewDialog` constructor to accept `List<ContextImage> initialImages`.

Initialize `VisualReviewDialog` state with copies of `initialImages`.

Implement `_addImages` in `VisualReviewDialog` to enforce max 5 images limit.

Modify `VisualReviewDialog.show` to accept `List<ContextImage> initialImages` and return `Future<List<ContextImage>?>`.

Update `WorkflowOrchestrator.runAutoPlanCycle` to invoke `onVisualReview` with `reviewContext` and use the returned list if not null.

Update `GlobalJobStarter.runPlanWorkflowAuto` `onVisualReview` callback signature to `Future<List<ContextImage>?> Function(List<ContextImage>)?`.

Update `AiCodeAssistantPage` `_onVisualReviewRequest` to match the new signature and call `VisualReviewDialog.show` with arguments.