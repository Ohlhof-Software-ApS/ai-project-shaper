# Applied tasks report

- Applied tasks: 9
- Created files: 1
  - lib/modules/code_assistant_page/utils/structured_payload_context_builder.dart

## Details by file
- lib/modules/code_assistant_page/utils/structured_payload_context_builder.dart
  - Create a shared structured-context helper that converts `ProjectSnapshotContext` into provider-ready pieces (discrete per-file entries + separate contextual sections + optional history messages) with explicit switches for when history is allowed. Keep output deterministic and null-safe.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/openai_data_source.dart
  - Refactor OpenAI data-source methods to consume the new shared helper so all structured calls use one consistent assembly path; keep conversation history enabled only for plan-generation and generic-assistant flows, and explicitly disabled for follow-up implementation/review flows.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_data_source.dart
  - Refactor Gemini data-source methods to consume the same shared helper pattern and enforce the same history boundary rule as OpenAI (plan-only for planning flow, disabled for follow-up implementation/review flows).
- lib/modules/code_assistant_page/utils/structured_input_normalizer.dart
  - Update plan-request normalization so any `//PLAN ...` input is always detached into a dedicated `PLAN REQUEST` section entry and merged safely with existing snapshot notes without losing prior note content.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Adjust `Plan implementation from prompt` triggers so both prompt-based and file-picker-based planning paths consistently provide structured context entries (including detached plan request) and pass selected conversation history only into the initial plan job.
  - Reword workflow/job labels and prompts from “Visual Review” to “Human Review” across orchestrator/job metadata/UI toggles, ensuring the pause/resume step still works exactly as before and remains integrated in the auto-run loop.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/coding_ai_requests_payloads.dart
  - Align OpenAI planning/review instruction text with the new unified contract language: explicit index alignment rules, structured multi-entry context handling, and clearer scope wording for implementation planning quality.
- lib/modules/code_assistant_page/ai_assistant/gemini_data_source_impl/gemini_payloads.dart
  - Align Gemini planning/review instruction text to the same contract semantics as OpenAI so both providers expect the same field behavior and planning-output discipline.
- lib/modules/code_assistant_page/widgets/visual_review_dialog.dart
  - Reword user-facing dialog copy from “Visual Review” to “Human Review” while preserving interaction behavior and image/context editing flow.
