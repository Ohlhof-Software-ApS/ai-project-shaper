# Applied tasks report

- Applied tasks: 12
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/job_models.dart
  - Introduce explicit job outcome metadata types for cancellation vs failure categories (user_cancelled/http_failure/network_failure/parse_failure/unknown_failure), including structured reason fields (status code, reason label, diagnostics) that UI can consume directly.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Populate new outcome metadata in job lifecycle: classify thrown exceptions deterministically (including parse failures such as HTTP 200 invalid JSON), preserve status-code labels, and mark user cancellation as terminal/non-retryable.
- lib/modules/code_assistant_page/widgets/job_tile.dart
  - Update job tile UI to render explicit human-readable state labels and failure reason badges/details (e.g., HTTP 500, HTTP 520, HTTP 499, HTTP 400, HTTP 200 - invalid JSON), clearly distinguishing cancellation from request/server failure.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Harden OpenAI datasource error mapping so HTTP/network/timeout/parse failures are surfaced with structured AiApiException subclasses and stable detailsCode labels suitable for retry classification and tile display.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart
  - Harden Gemini API client failure mapping to structured retry-aware exception categories (http/network/timeout/parse) with deterministic detailsCode values and no ambiguous unknown errors for known failure modes.
- lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_api_client.dart
  - Align Black Forest API client failure handling with the same structured failure model (start/poll/download phases), including parse-failure classification and retryable metadata consistency.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Refactor orchestrator retry logic to the required policy: max 5 total attempts for retryable failures only, immediate attempt #2, and attempt #3+#4+#5 delta-based 60s backoff when previous-attempt delta <= 15s.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Apply the same retry/backoff/cancellation policy to QA orchestrator flows (update/run/agentic), ensuring cancellation terminates sequence and enters summary-closure behavior without scheduling further orchestration steps.
- lib/modules/code_assistant_page/utils/global_job_starter.dart
  - Implement robust orchestration-group cancellation propagation in global starter so cancelling a parent/grouped run halts downstream steps, disables auto-resume for that group, and preserves user-visible terminal cancellation context.
- lib/qa_runtime_templates/ai_integration_test.dart
  - Add explicit start-screen progression resilience logic and observability: when semantic-center tap is ineffective, execute deterministic finder-based escalation attempts and emit dedicated fallback/escalation events before terminal finish_bug.
- lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart
  - Remove or make configurable the aggressive 3-minute Gemini runtime planner timeout gate to keep long planner calls reliability-first; ensure no short hard timeout truncates valid large-context requests.
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Increment QA runtime template registry version and refresh changelog entries to accurately document finalized runtime contract/behavior changes (failure taxonomy, retry/backoff waiting behavior, cancellation semantics, observability updates).

