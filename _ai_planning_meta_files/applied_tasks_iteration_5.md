# Applied tasks report

- Applied tasks: 2
- Created files: 0

## Details by file
- test/modules/code_assistant_page/ai_assistant/openai_structured_payload_mapping_test.dart
  - Add OpenAI regression tests that intercept the JSON request body sent by `OpenAiDataSource` (using an injected/mock `http.Client`) and assert structured mapping/scoping rules for targeted flows. Cover at least: `planImplementation`, `continueCode`, `reviewImplementation`, `reviewTests`, `implementTests`, `planQaUpdates`, `reviewTestImplementation`. For plan: assert payload contains one distinct `input_text` entry per attached file from `ProjectSnapshotContext.coreFiles`, separate entries for tests/assets/note sections, and conversation-history messages when `conversationHistoryJson` is provided. For non-plan targeted methods: assert no conversation-history message block is present (only the expected user content + structured file/context entries). Add explicit negative assertions so tests fail if conversation history accidentally appears in non-plan requests.
- test/modules/code_assistant_page/ai_assistant/gemini_structured_payload_mapping_test.dart
  - Add Gemini regression tests with a capturing/fake `GeminiApiClient` (inject via `GeminiDataSource(apiClient: ...)`) and assert `generateContent` payload `contents[0].parts` mapping for targeted flows. For plan: verify one part per attached file plus separate parts for note/tests/assets and conversation history entries. For non-plan targeted methods (`continueCode`, `reviewImplementation`, QA review/update calls): verify structured file parts are still present but conversation history parts are absent. Include strict assertions on index-sensitive fields (`tasks` vs `fileNameToAddTheTaskTo`) by feeding mocked model JSON responses through the corresponding result parsers, ensuring schema/field expectations remain aligned and regressions are caught.
