# Applied tasks report

- Applied tasks: 2
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Refactor `WorkflowOrchestrator._handleImageGenerations(...)` to use the same orchestrator retry policy as `_startWithRetries(...)`: max 5 attempts total, immediate retry attempt #2, and delta-based evaluation for attempts #3/#4/#5 with a visible ~60s waiting job when prior-attempt start delta is <=15s.
  - Remove silent fixed-delay backoff (`Future.delayed(const Duration(seconds: 3))`) from image-asset retries and gate retries by structured retryability (`job.outcome.retryable`) while keeping cancellation terminal (no further retries once cancelled).

