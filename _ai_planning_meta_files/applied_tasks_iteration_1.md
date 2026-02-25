# Applied tasks report

- Applied tasks: 11
- Created files: 1
  - test/modules/code_assistant_page/payload_context_rollout_test.dart

## Details by file
- lib/modules/code_assistant_page/ai_assistant/ai_data_source/ai_data_source.dart
  - Extend `AiDataSource` method contracts used by planning/implementation/review orchestration to accept structured context attachments (at minimum optional `ProjectSnapshotContext? projectSnapshotContext`; and for planning optional `String? conversationHistoryJson` where needed). Update all interface method declarations consistently so OpenAI/Gemini implementations compile and can receive unified context input without relying on monolithic snapshot strings.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Update OpenAI coding payload request classes so planning/review/update payload builders can receive and forward attached project files/conversation context through `OpenAiRequestPayload` fields, not only plain text input. Ensure constructors expose optional attachment fields where rollout is required and keep old call patterns backward compatible.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/qa_ai_requests_payloads.dart
  - Update OpenAI QA payload request classes to support the same structured attachment pattern (project files and contextual sections as separate entries) so QA planning/review/implementation flows do not depend on one giant concatenated input string.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Refactor `OpenAiDataSource` to build and attach structured context for all relevant flows (plan/update/review/evaluate/QA) using per-file entries. Implement helper mapping from `ProjectSnapshotContext` into `projectFiles` + optional textual sections (tests/assets/note). Wire conversation history into `planImplementation` request path only when explicitly supplied. Maintain fallback behavior when no structured context is provided.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Refactor `GeminiDataSource` to mirror the same behavior by converting `ProjectSnapshotContext` into `extraParts` (one text part per file, plus dedicated optional sections for tests/assets/note/history). Apply this across plan/update/review/evaluate/QA methods so Gemini is no longer behind OpenAI regarding structured file attachments.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Align Gemini plan/review instruction payloads with the updated OpenAI-equivalent intent for plan jobs (including support for extra user prompt and optional conversation context semantics) and keep schema output requirements unchanged (`tasks`/`fileNameToAddTheTaskTo` index matching, acceptance criteria quality, etc.).
- lib/modules/code_assistant_page/services/code_file_import_service.dart
  - Enhance `CodeFileImportService` result model to optionally expose structured file objects (path + content) in addition to legacy combined prompt string, so file-picker plan flows can attach selected files as discrete payload entries without reparsing a giant text blob.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Refactor `AiCodeAssistantPage` plan entrypoints: (1) `_planFromPrompt` should send user plan prompt as its own entry and pass project snapshot as structured context; (2) file-picker plan flow should pass selected files as structured entries. In both plan entrypoints, include selected conversation history if `_conversationRefs` is non-empty. Ensure this history is attached only to the plan-generation call.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Update `WorkflowOrchestrator` to request fresh project state as structured context and pass it through datasource update/review calls (no giant concatenated snapshots where avoidable). Explicitly do not forward conversation history into iterative continue/review loop jobs.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Update `QaWorkflowOrchestrator` similarly to use structured context attachments for QA plan/review/implement calls, preserving current git/session behavior. Ensure test snapshots/assets/context are attached as dedicated entries rather than merged into a single long input blob whenever datasource supports it.
- test/modules/code_assistant_page/payload_context_rollout_test.dart
  - Add regression tests validating: (a) plan job payload contains structured per-file entries; (b) conversation history is included for plan jobs when selected; (c) conversation history is absent from follow-up continue/review jobs; (d) both OpenAI and Gemini mapping helpers produce deterministic structured parts from the same `ProjectSnapshotContext`.
