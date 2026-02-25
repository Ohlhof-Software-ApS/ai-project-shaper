# Applied tasks report

- Applied tasks: 8
- Created files: 3
  - test/modules/code_assistant_page/ai_assistant/openai_structured_payload_mapping_test.dart
  - test/modules/code_assistant_page/ai_assistant/gemini_structured_payload_mapping_test.dart
  - test/modules/code_assistant_page/utils/conversation_scope_orchestrator_test.dart

## Details by file
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/legacy_ai_requests_payloads.dart
  - Remove the self-import of `legacy_ai_requests_payloads.dart` from within the same file and verify there are no circular/self-library import issues left in OpenAI payload declarations. Keep all existing payload classes intact, but ensure this library can be analyzed/compiled cleanly without self-references.
- lib/modules/code_assistant_page/utils/project_config.dart
  - Harden `ProjectConfigProvider.getCoreProjectFolderPath(...)` so it never throws when `.ai_shaper.json` is missing/invalid. Add a deterministic fallback strategy (e.g., `lib` if present, else `src`, else project root) and return a valid path string. This is required to keep structured snapshot building and orchestration flows operational in non-configured projects.
- lib/modules/code_assistant_page/utils/project_snapshot_builder.dart
  - Make `ProjectSnapshotBuilder` methods resilient: `buildStructuredCoreSnapshot`, `buildWholeCoreProjectFolderSnapshot`, and `buildProjectSnapshotContext` should degrade gracefully when core folder resolution fails or folders are missing. Return empty/partial context instead of throwing, and preserve legacy compatibility. Ensure plan/update/review callers can still proceed with minimal context.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - In `_planFromPrompt` (`AiCodeAssistantPage`), add explicit fallback behavior: if structured snapshot construction fails or returns no usable structured content, still invoke `ds.planImplementation(...)` with the user plan prompt (and selected conversation history) using legacy-compatible input-only mode. Do not abort the plan job solely because structured context is unavailable.
- lib/modules/code_assistant_page/widgets/job_result_viewer.dart
  - Migrate manual plan panel actions in `JobResultViewer` (`_onRunUpdateFromTodos`, `_onRunReview`) from monolithic `buildWholeCoreProjectFolderSnapshot()` strings to structured `ProjectSnapshotContext` attachments (`projectSnapshotContext:`) when calling `continueCode` and `reviewImplementation`. Keep a safe fallback to legacy string input if structured snapshot cannot be built, so behavior remains backward compatible.
- test/modules/code_assistant_page/ai_assistant/openai_structured_payload_mapping_test.dart
  - Add regression tests for OpenAI payload construction that validate: (1) plan/update/review/QA payloads include one `input_text` entry per attached file when `ProjectSnapshotContext.coreFiles` is provided; (2) optional sections (tests/assets/note) are emitted as separate entries; (3) conversation history is included for plan payloads; and (4) conversation history is absent in non-plan payloads (`continueCode`, `reviewImplementation`, QA update/review calls).
- test/modules/code_assistant_page/ai_assistant/gemini_structured_payload_mapping_test.dart
  - Add equivalent regression tests for Gemini payload/parts mapping that validate: (1) one `parts` entry per attached file, (2) separate optional parts for tests/assets/note/history, (3) history included in plan generation requests, and (4) history not present in non-plan update/review payloads. Ensure tests fail if history leaks into non-plan jobs.
- test/modules/code_assistant_page/utils/conversation_scope_orchestrator_test.dart
  - Add an orchestration-level scoping test using a fake/spying `AiDataSource` to verify conversation history boundaries end-to-end: selected conversation history must be forwarded into the plan-generation call that yields `CodePlanResult`, but must not be forwarded into subsequent auto-loop steps (`taskApply`/`continueCode`/`reviewImplementation` and QA subjobs). Include assertions that catch regressions in this boundary.
