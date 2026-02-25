# Applied tasks report

- Applied tasks: 4
- Created files: 4
  - test/modules/code_assistant_page/ai_assistant/open_ai/openai_structured_context_payload_test.dart
  - test/modules/code_assistant_page/ai_assistant/gemini/gemini_structured_context_payload_test.dart
  - test/modules/code_assistant_page/ai_assistant/plan_provider_contract_alignment_test.dart
  - test/modules/code_assistant_page/utils/orchestrator_structured_context_smoke_test.dart

## Details by file
- test/modules/code_assistant_page/ai_assistant/open_ai/openai_structured_context_payload_test.dart
  - Add OpenAI structured-context regression tests using an injected `http` mock client in `OpenAiDataSource` to capture serialized request JSON. Cover `planImplementation`, `continueCode`, `reviewImplementation`, and QA methods (`reviewTests`, `implementTests`, `planQaUpdates`, `reviewTestImplementation`). Assert that: (1) each `ProjectFile` is emitted as a distinct `input_text` entry; (2) note/tests/assets are emitted as separate entries in `contextSections`; (3) conversation history is included for plan calls when provided; and (4) conversation history is absent for non-plan calls. Also add fallback tests where `ProjectSnapshotContext` is null/empty to ensure legacy-compatible execution without null/type crashes.
- test/modules/code_assistant_page/ai_assistant/gemini/gemini_structured_context_payload_test.dart
  - Add Gemini structured-context regression tests with a recording fake `GeminiApiClient` injected into `GeminiDataSource` so generated payload maps can be asserted without network calls. Cover plan/update/review/QA methods and verify `contents[0].parts` includes one part per attached file and separate parts for note/tests/assets/history. Explicitly assert conversation history is present only in plan/generic flows and absent from non-plan flows. Include fallback coverage for `coreSnapshot`-only and empty-context inputs to guard null/typing regressions.
- test/modules/code_assistant_page/ai_assistant/plan_provider_contract_alignment_test.dart
  - Add cross-provider plan-contract alignment tests to ensure OpenAI and Gemini plan/review payload contracts stay equivalent. Assert required schema fields include `result`, `tasks`, `fileNameToAddTheTaskTo`, `acceptanceCriteria`, and `commit_message` where applicable; assert both provider instruction texts explicitly require strict index correspondence between `tasks` and `fileNameToAddTheTaskTo`; and assert review payloads keep the same task/file-list semantics when acceptance criteria are unmet.
- test/modules/code_assistant_page/utils/orchestrator_structured_context_smoke_test.dart
  - Add a lightweight orchestration smoke test harness (using temporary project dirs and a fake `AiDataSource`) for `WorkflowOrchestrator` to verify structured snapshot propagation through auto-loop subjobs. The test must assert that update/review calls receive `ProjectSnapshotContext` and that conversation history is not threaded into non-plan orchestration paths. Include a regression assertion that the flow still schedules git summary output job(s) so branch/summary behavior is not silently dropped during future refactors.
