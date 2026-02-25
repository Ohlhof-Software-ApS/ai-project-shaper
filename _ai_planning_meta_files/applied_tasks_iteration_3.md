# Applied tasks report

- Applied tasks: 4
- Created files: 3
  - test/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source_structured_payload_test.dart
  - test/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source_structured_payload_test.dart
  - test/modules/code_assistant_page/utils/workflow_orchestrator_conversation_scope_test.dart

## Details by file
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Refactor `GeminiDataSource` to support dependency injection of `GeminiApiClient` (or a small transport interface) so tests can capture outgoing payloads without real network calls. Keep constructor backward-compatible by defaulting to the current internal client creation path. Ensure no behavior changes in production usage.
- test/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source_structured_payload_test.dart
  - Add OpenAI regression tests that validate structured payload construction for `planImplementation`, `continueCode`, `reviewImplementation`, `reviewTests`, `implementTests`, `planQaUpdates`, and `reviewTestImplementation`. Assert that: (a) `projectFiles` become one `input_text` item per file in request JSON, (b) note/tests/assets are separate context entries, (c) plan requests include parsed conversation history when provided, (d) non-plan flows do not include history messages, and (e) null snapshot inputs fall back safely without throwing.
- test/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source_structured_payload_test.dart
  - Add Gemini regression tests (using injected fake client) that validate `parts` mapping for the same targeted methods. Assert that: (a) one part is emitted per attached file, (b) optional note/tests/assets/history each appear as separate parts, (c) plan flow includes history when provided, (d) non-plan update/review/QA flows exclude history by default, and (e) null structured context still executes with safe fallback behavior.
- test/modules/code_assistant_page/utils/workflow_orchestrator_conversation_scope_test.dart
  - Add orchestrator-scoping regression tests with a fake `AiDataSource` to verify conversation-history boundaries at workflow level: planning entry includes history input, while subsequent auto-loop operations (`continueCode`, `reviewImplementation`, and related subjobs) do not propagate conversation history and still complete using structured snapshot context. Make tests fail if history leaks into non-plan jobs.
