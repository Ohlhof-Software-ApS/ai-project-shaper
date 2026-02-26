# Applied tasks report

- Applied tasks: 11
- Created files: 6
  - lib/modules/code_assistant_page/models/qa_agentic_settings.dart
  - lib/qa_runtime_templates/helper/ai_runtime_settings.dart
  - lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart
  - lib/qa_runtime_templates/helper/ai_runtime_ai_data_source.dart
  - lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart
  - lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart

## Details by file
- lib/modules/code_assistant_page/utils/qa_runtime_installer.dart
  - Change runtime template source resolution to always use `kAiShaperProjectRootPath` as default installer source root, keep target writes under selected target project, and hard-fail with actionable error messages when template source folder/files are missing. Ensure installer behavior remains deterministic and independent from current target selection state.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Refactor agentic run orchestration to: (a) create installer with `templateProjectRoot: kAiShaperProjectRootPath`, (b) enforce Flutter-only target guard (`pubspec.yaml` existence) before install/run, and (c) inject provider/runtime defines (provider id, endpoints, model, verbosity, max tokens, thinking level, API key values when known) into the `flutter drive` command for the target runtime.
- lib/modules/code_assistant_page/models/qa_agentic_settings.dart
  - Add a dedicated `QaAgenticSettings` model to represent runtime-configurable AI options (provider override if needed, model, verbosity, max output tokens, thinking level/effort, endpoint overrides) with sane defaults and serialization helpers for orchestration define mapping.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Extend Agentic QA controls in `AiCodeAssistantPage` with a compact settings UI for the new runtime fields (verbosity, max tokens, thinking level, model, optional endpoint override), bind them to local state/model, and pass settings into `runAgenticQaFlow` so orchestration uses user-selected runtime config.
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Update runtime template registry version and manifest list to include all new runtime AI helper template files (settings/payload/interface/openai/gemini), guaranteeing full install of direct-provider planner runtime dependencies into target projects.
- lib/qa_runtime_templates/ai_integration_test.dart
  - Refactor `qa_runtime_templates/ai_integration_test.dart` to remove backend planner dependency and directly request next action via runtime AI data source abstraction each loop iteration. Keep loop guard, semantic dump, action execution, screenshot marker emissions, and final report marker behavior intact.
- lib/qa_runtime_templates/helper/ai_runtime_settings.dart
  - Add runtime define parser/helper for target project execution (`ai_runtime_settings.dart`) that reads and validates injected values (provider, endpoint, model, verbosity, max tokens, thinking level, api key, scenario/goal/session) and exposes a strongly-typed config consumed by the runtime planner.
- lib/qa_runtime_templates/helper/ai_runtime_next_action_payload.dart
  - Create a dedicated next-action payload contract (`ai_runtime_next_action_payload.dart`) with strict allowed action set and parsing/validation helpers so runtime decision IO stays structured and aligned with the main app’s robust payload discipline.
- lib/qa_runtime_templates/helper/ai_runtime_ai_data_source.dart
  - Implement runtime shared AI planner interface/factory (`ai_runtime_ai_data_source.dart`) that chooses OpenAI vs Gemini by injected provider setting, normalizes decision responses into the action contract object, and provides safe fallback diagnostics handling.
- lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart
  - Implement OpenAI runtime planner data source (`ai_runtime_openai_data_source.dart`) using the same proven call/payload pattern as this repository’s OpenAI integration (Responses API style, strict json schema output request, structured extraction logic), and map output into next-action payload contract.
- lib/qa_runtime_templates/helper/ai_runtime_gemini_data_source.dart
  - Implement Gemini runtime planner data source (`ai_runtime_gemini_data_source.dart`) using the same proven call/payload pattern as this repository’s Gemini integration (`generateContent`, system instruction + json schema config, first-json extraction strategy), and map output into next-action payload contract.

