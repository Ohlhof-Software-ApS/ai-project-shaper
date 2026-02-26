# Applied tasks report

- Applied tasks: 12
- Created files: 1
  - lib/qa_runtime_templates/helper/ai_runtime_project_snapshot_builder.dart

## Details by file
- lib/qa_runtime_templates/helper/ai_runtime_project_snapshot_builder.dart
  - Add a lightweight runtime snapshot builder that walks the target project root at runtime, filters out obvious dev/metadata paths, reads text files safely, and emits deterministic per-file entries formatted exactly like regular OpenAI file entries (`input_text` with `//beginning of new file. file name: ...` + file content).
- lib/qa_runtime_templates/helper/ai_runtime_openai_data_source.dart
  - Refactor runtime OpenAI request construction so **every** agentic runtime OpenAI call (next-action and screenshot-review) injects a freshly built full project snapshot as individual file text entries on each call; add an in-code `IMPORTANT` note stating this format must mirror the regular app OpenAI payload contract exactly.
- lib/qa_runtime_templates/helper/ai_runtime_ai_data_source.dart
  - Extend the runtime AI datasource abstraction/factory to support both next-action and screenshot-review requests from the runtime path while routing execution through OpenAI-only runtime wiring (Gemini runtime execution path disabled, references retained).
- lib/qa_runtime_templates/ai_integration_test.dart
  - Update the runtime loop to use the runtime datasource screenshot-review call path (instead of relying on host-side review), capture/propagate review outputs in runtime events/report payloads, and keep next-action planning + screenshot-review inside the copied runtime flow.
- lib/qa_runtime_templates/helper/ai_runtime_settings.dart
  - Normalize runtime provider behavior to OpenAI-only for this temporary phase by forcing effective runtime provider/model resolution accordingly, while keeping Gemini constants/enums present but marked as temporarily disabled in runtime decisioning.
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Register/copy the new runtime snapshot helper (and any updated runtime helper dependencies) in the QA runtime template registry and bump runtime manifest/version metadata so target projects receive the new runtime-only snapshot behavior consistently.
- lib/modules/code_assistant_page/utils/qa_workflow_orchestrator.dart
  - Adjust agentic orchestration parsing/consumption so runtime-emitted screenshot-review results are consumed directly and host orchestration no longer performs its own AI screenshot-review HTTP call for this runtime path, preventing runtime behavior from leaking into regular provider flows.
- lib/modules/code_assistant_page/code_assistant_page.dart
  - Restrict the Agentic QA runtime settings UI picker so only OpenAI is selectable during this temporary mode; hide/disable Gemini selection and Gemini endpoint runtime wiring inputs in that dialog path.
- lib/modules/code_assistant_page/models/qa_agentic_settings.dart
  - Constrain agentic runtime define-map emission to OpenAI-only execution semantics (provider define and runtime fields), while preserving Gemini fields in the settings model as dormant for future re-enable.
- lib/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_request_payload.dart
  - Insert a clear `IMPORTANT` source-of-truth comment in the regular OpenAI payload implementation documenting it as the single canonical format/behavior definition for structured file attachments that runtime code must mirror.
- lib/modules/code_assistant_page/utils/workflow_orchestrator.dart
  - Make implementation-loop retry logic treat `JobStatus.cancelled` as terminal (no retry attempt scheduling) and ensure auto-loop exits cleanly without enqueueing follow-up apply/update/review jobs after user cancellation.
- lib/modules/code_assistant_page/utils/global_job_starter.dart
  - Harden auto-resume/watch logic so cancelled/removed jobs can never trigger resume/requeue behavior for plan groups; clear or ignore auto-resume eligibility when cancellation is detected.

