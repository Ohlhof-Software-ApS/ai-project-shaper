# Applied tasks report

- Applied tasks: 4
- Created files: 0

## Details by file
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Replace the backoff trigger condition in `_startWithRetries` so attempts #3+#4+#5 evaluate the delta between the previous two attempts (not just the previous attempt duration). Keep attempt #2 immediate, keep visible wait job insertion, and preserve cancellation short-circuit behavior.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Apply the same delta-based retry trigger correction in `_startWithPolicyRetries` for QA orchestration, including the same immediate-attempt-2 and visible wait-job semantics.
- lib/qa_runtime_templates/helper/ai_runtime_project_snapshot_builder.dart
  - Update runtime snapshot collection so planner requests include full project per-file context entries (or an acceptance-compliant equivalent) instead of truncating by `_maxFileBytes`/`_maxTotalBytes`; keep deterministic ordering and provider-compatible per-file attachment format.
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - After implementing the retry/backoff contract fix, increment `runtimeVersion` and update changelog text to explicitly document the delta-based backoff rule and any runtime context-attachment contract adjustments.


## Host-scope guard (implementation-plan auto-loop)

The following plan-origin tasks were skipped to protect host-scope test surfaces (`test/` and root `integration_test/`) during implementation-plan flow:

- #4
  - target: `test/modules/code_assistant_page/utils/workflow_orchestrator_retry_policy_test.dart`
  - normalized: `test/modules/code_assistant_page/utils/workflow_orchestrator_retry_policy_test.dart`
  - reason: Target resolves to project-root test/ which is disallowed for implementation-plan task application.
  - task: Add regression tests covering: (a) attempt #2 no-delay, (b) attempts #3+#4+#5 backoff gate based on delta between previous two attempts, and (c) visible wait job creation when the threshold condition is met.
