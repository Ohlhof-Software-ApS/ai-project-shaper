# Applied tasks report

- Applied tasks: 16
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/job_models.dart
  - Introduce explicit job outcome metadata types/enums for cancellation vs failure categories (user_cancelled, http_failure, parse_failure, network_failure, unknown_failure) and structured reason payload fields that can carry status code and human-readable reason details for tile rendering.
- lib/modules/code_assistant_page/utils/job_manager.dart
  - Populate and persist the new outcome metadata in the job lifecycle: map thrown HTTP/network/parse exceptions into the new failure categories, preserve status-code-specific details, and explicitly mark user-initiated cancellation as terminal/non-retryable.
- lib/modules/code_assistant_page/widgets/job_tile.dart
  - Update tile rendering to show explicit state labels and reason badges so users can immediately distinguish cancel vs fail, and see specific failure descriptors (`HTTP 500`, `HTTP 520`, `HTTP 499`, `HTTP 400`, `HTTP 200 - invalid JSON`, etc.) directly on the job tile.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Refactor `_startWithRetries` to implement the new retry policy contract for orchestrated jobs: up to 5 total attempts for retryable HTTP/parse/network failures, immediate first retry, and delta-based 60s backoff (with visible waiting feedback task) on subsequent retries when last-attempt delta is <=15s.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Apply the same retry/cancellation semantics in QA orchestration paths so agentic/QA update/run flows use consistent retryable-failure handling, never retry user-cancelled jobs, and terminate into summary closure behavior when cancellation occurs mid-flow.
- lib/modules/code_assistant_page/utils/global_job_starter.dart
  - Add explicit orchestration-group cancellation propagation + waiting task support in the global starter so cancellation of a grouped run halts subsequent orchestration steps and preserves user-visible waiting/cancel context cleanly.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Harden OpenAI datasource error classification so all HTTP call and response parsing failures are surfaced with structured, retry-classifiable exception details (including 200-with-invalid-JSON parse failures).
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_api_client.dart
  - Harden Gemini API client error classification similarly: include deterministic mapping for 4xx/5xx, socket/client exceptions, timeouts, and JSON parse failures with retry-classifiable metadata.
- lib/modules/code_assistant_page/ai_assistant/black_forest_impl/black_forest_api_client.dart
  - Harden Black Forest API client failure classification similarly for start/poll/download phases so all request/response parsing failures are surfaced in the unified retry/failure model.
- lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart
  - Strengthen runtime planner payload parsing for full backward compatibility (`target_id` legacy + `target` object) with explicit parse diagnostics (`parse_error`, message, diagnostics) and deterministic safe fallback construction on invalid payloads.
- lib/qa_runtime_templates/helper/ai_prompt_builder.dart
  - Tighten planner prompt contract text to clearly enforce allowed target strategies and single-action structured JSON output shape, including explicit target-locator field requirements and compatibility guidance.
- lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart
  - Ensure OpenAI runtime planner/screenshot request schemas include the new target object fields while preserving legacy compatibility fields, and propagate parse diagnostics through runtime response handling paths without silent no-ops.
- lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart
  - Ensure Gemini runtime planner/screenshot request behavior mirrors OpenAI contract fields/diagnostics and keep long-call reliability-first behavior by avoiding aggressive short timeout gating for planner calls.
- lib/qa_runtime_templates/helper/ai_action_executor.dart
  - Augment executor resolution behavior/telemetry to guarantee deterministic strategy-chain reporting (`semantic_id -> by_key -> by_type -> by_text -> by_tooltip -> coordinates`) with recorded used strategy and fallback-attempt traces in output data.
- lib/qa_runtime_templates/ai_integration_test.dart
  - Update runtime loop handling to strengthen observability lifecycle emission and ineffective-action escalation behavior (including start-screen progression resilience when semantic-tap is ineffective and deterministic fallback/escalation events are emitted).
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Increment runtime template registry version and update the embedded runtime changelog notes so installer manifest/runtime contract documentation remain consistent with deployed behavior changes.

