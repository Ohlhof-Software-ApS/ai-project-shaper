## Acceptance Criteria Review Report

I reviewed the provided snapshot against all listed acceptance criteria.

### 1) Explicit distinction between user cancellation and request/server failure in runtime states + UI labels
**Verdict: ✅ Met**
- Runtime model distinguishes cancellation vs failure categories:
  - `lib/modules/code_assistant_page/utils/job_models.dart` (`JobOutcomeCategory.userCancelled` vs failure categories)
  - `lib/modules/code_assistant_page/utils/job_manager.dart` (`_markCancelled`, `_buildOutcomeFromThrown`)
- UI tile rendering shows differentiated state badges and details:
  - `lib/modules/code_assistant_page/widgets/job_tile.dart` (`_buildStateBadge`, `_buildFailureBadges`)

### 2) Failed job tiles show specific reason detail (HTTP/status/parse labels)
**Verdict: ✅ Met**
- Reason labeling includes HTTP status and parse-failure label:
  - `lib/modules/code_assistant_page/utils/job_manager.dart` (`_reasonLabelFromAiException`, FormatException mapping to `HTTP 200 - invalid JSON`)
- Tile badges expose reason/status/details/phase/retryability:
  - `lib/modules/code_assistant_page/widgets/job_tile.dart` (`_buildFailureBadges`)

### 3) Retryable HTTP/network/parse failures retried up to 4 retries (5 total attempts)
**Verdict: ✅ Met**
- Main orchestration retry policy:
  - `lib/modules/code_assistant_page/utils/workflow_orchestrator.dart` (`_startWithRetries`, default `maxAttempts = 5`)
- QA orchestration retry policy:
  - `lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart` (`_startWithPolicyRetries`, default `maxAttempts = 5`)

### 4) Retry attempt #2 is immediate (no delay)
**Verdict: ✅ Met**
- Backoff wait only begins from attempt `>= 3`:
  - `workflow_orchestrator.dart` / `qa_workflow_orchestrator.dart` retry loops

### 5) Attempts #3+#4+#5 use delta(previous two attempts) and wait ~60s when delta <= 15s
**Verdict: ✅ Met**
- Delta logic implemented against previous two attempt start times:
  - `workflow_orchestrator.dart` (`_deltaBetweenPreviousAttemptStarts`)
  - `qa_workflow_orchestrator.dart` (`_deltaBetweenPreviousAttemptStarts`)
- Visible ~60s wait inserted conditionally:
  - `_runVisibleBackoffWait(... waitDuration: Duration(seconds: 60))`

### 6) Waiting behavior is visible in job list (no silent sleep)
**Verdict: ✅ Met**
- Backoff uses explicit scheduled jobs (`JobType.generic`) with wait prompts/titles:
  - `workflow_orchestrator.dart` / `qa_workflow_orchestrator.dart` (`_runVisibleBackoffWait`)
- Thus backoff appears as user-visible runtime jobs.

### 7) User cancellation is terminal, non-retryable, halts grouped orchestration, with closure behavior
**Verdict: ✅ Met**
- Group cancellation propagation:
  - `lib/modules/code_assistant_page/utils/global_job_starter.dart` (`markGroupCancelled`, group-wide active job cancellation)
  - `lib/modules/code_assistant_page/utils/job_manager.dart` (`removeJob` sibling/group cancellation)
- Retry suppression for cancellation:
  - `_isRetryableFailure` checks `userCancelled`
- Closure/summarization on QA flow cancellation:
  - `qa_workflow_orchestrator.dart` (`_persistCancellationClosure`, cancellation summary paths)

### 8) Runtime planner parsing supports legacy `target_id` and new `target` object
**Verdict: ✅ Met**
- Action parser bridges legacy/new target formats:
  - `lib/qa_runtime_templates/helper/ai_action_models.dart` (`AiAction.fromJson`)
  - `lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart` (`RuntimePlannerAction._normalize`)

### 9) Invalid planner payloads produce explicit diagnostics + deterministic safe fallback
**Verdict: ✅ Met**
- Structured parse diagnostics (`parse_error`, message, diagnostics) and safe fallback paths:
  - `ai_runtime_next_action_payload.dart` (`RuntimeNextActionPayload.safeFallback`, `fromModelJson`)
  - `ai_action_models.dart` (`AiActionDecision.fromPlannerResponse` fallback)
- Runtime loop emits parse/fallback telemetry:
  - `lib/qa_runtime_templates/ai_integration_test.dart`

### 10) Planner instructions/schemas document allowed target strategies and single-action JSON; OpenAI+Gemini include target object + legacy compatibility
**Verdict: ✅ Met**
- Contract documented in planner prompt:
  - `lib/qa_runtime_templates/helper/ai_prompt_builder.dart`
- OpenAI schema includes `action.target` + `target_id`:
  - `lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart`
- Gemini schema includes `action.target` + `target_id`:
  - `lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart`

### 11) Planner requests include scenario, goal, step, history, semantic context, and full per-file project context each loop
**Verdict: ✅ Met**
- Loop input includes scenario/goal/step/history/semantic nodes:
  - `lib/qa_runtime_templates/ai_integration_test.dart` (`RuntimePlannerTurnInput`)
- Per-turn provider payload includes full per-file attachments:
  - `ai_runtime_openai_data_source.dart` / `ai_runtime_gemini_data_source.dart`
  - `ai_runtime_project_snapshot_builder.dart` (deterministic per-file entries, no truncation contract note)

### 12) Executor strategy chain is deterministic and telemetry records attempts + used strategy
**Verdict: ✅ Met**
- Strategy order implemented exactly:
  - `lib/qa_runtime_templates/helper/ai_action_executor.dart` (`semantic_id -> by_key -> by_type -> by_text -> by_tooltip -> coordinates`)
- Attempt-level telemetry included in executor data and emitted:
  - `ai_action_executor.dart` + `ai_integration_test.dart` (`_emitResolutionLifecycleEvents`)

### 13) Start-screen progression resilience with deterministic escalation
**Verdict: ✅ Met**
- Repeated ineffective tap escalation path implemented:
  - `lib/qa_runtime_templates/ai_integration_test.dart` (`_attemptStartScreenEscalation`)
- Includes alternative semantic tap, type-based tap attempts, and scroll fallback.

### 14) Structured observability events for planner/action-resolution lifecycle incl. failures/fallbacks, preserving markers
**Verdict: ✅ Met**
- Event markers preserved:
  - `AI_SHAPER_RUNTIME_EVENT`, `AI_SHAPER_RUNTIME_REPORT`, screenshot marker handling
- Lifecycle/failure/fallback events are emitted in runtime loop:
  - `ai_integration_test.dart`

### 15) Repeated unchanged post-action state detected and escalated deterministically
**Verdict: ✅ Met**
- Post-action state hash comparison + per-action ineffective counter:
  - `ai_integration_test.dart` (`ineffectiveActionCounts`, threshold handling)
- Escalates to recovery attempts, then deterministic `finish_bug` path.

### 16) Reliability-first long planner calls (no aggressive short timeout truncation)
**Verdict: ✅ Met**
- Runtime OpenAI planner call does not introduce short hard response timeout:
  - `ai_runtime_openai_data_source.dart`
- Gemini runtime path likewise avoids short response timeout gate (only connection timeout configured).

### 17) `qa_runtime_template_registry.dart` version increment + changelog aligned with behavior changes
**Verdict: ✅ Met**
- Runtime version present and changelog updated:
  - `lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart`
  - `runtimeVersion = '1.8.0'` with notes covering retry/backoff delta logic, context attachment contract, and cancellation semantics.

---
## Overall Conclusion
All listed acceptance criteria are implemented in the provided snapshot.
