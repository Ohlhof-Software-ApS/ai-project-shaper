I have planned the implementation of the Visual Review feature and the integration of context images into the auto-run loop.

### 1. Visual Review Dialog & UI
- **New Widget**: `VisualReviewDialog` created to handle the mandatory visual review step. It supports adding screenshots (via file picker) and descriptions, returning a list of `ContextImage`s.
- **CodeAssistantPage**: Added a 'Visual Review' checkbox (default true). The `runPlanWorkflowAuto` call now receives the current `_contextImages` and a callback to open the dialog.

### 2. Auto-Run Loop Logic
- **WorkflowOrchestrator**: Updated `runAutoPlanCycle` to accept `contextImages` and a `visualReviewCallback`.
- **Execution Flow**: 
  - The `update` job (coding) now receives the base `contextImages`.
  - Before the `review` job, the orchestrator awaits the `visualReviewCallback` (if provided). 
  - Any extra images returned are appended to the base context images for the review job only.

### 3. Data Source Adjustment
- **GeminiDataSource**: Relaxed the strict 5-image limit in `_buildContextParts` to allow all provided images to be sent. This ensures that when base images + extra visual review images exceed 5, all are included as requested.

### 4. Global Job Starter
- **GlobalJobStarter**: Updated `runPlanWorkflowAuto` signature to pass through the context images and review callback.