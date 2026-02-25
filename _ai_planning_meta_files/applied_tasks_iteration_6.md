# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/qa_runtime_templates/helper/ai_semantic_dump.dart
  - Resolve the compile-risk TODO in semantic dumping by replacing unsupported `SemanticsNode` action checks with stable semantics-data based checks (or equivalent supported API), while preserving deterministic node ordering and required output fields (`id/type/text/enabled/tappable/textInput/bounds`) plus state-hash generation.
- lib/modules/code_assistant_page/utils/qa_runtime_template_registry.dart
  - Bump `QaRuntimeTemplateRegistry.runtimeVersion` to reflect runtime template behavior changes so installer manifest auditing remains version-accurate across target projects.
- lib/qa_runtime_templates/docs/qa_agentic_runtime_runbook.dart
  - Replace the placeholder TODO content with a complete commented runbook that mirrors actual implementation flow names/phases (`Run Agentic QA`, install, run, report, auto-fix), includes prerequisites, exact local execution steps, artifact locations, and troubleshooting guidance for running against another local target project.
