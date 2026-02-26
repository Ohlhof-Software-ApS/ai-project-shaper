# Applied tasks report

- Applied tasks: 3
- Created files: 0

## Details by file
- lib/constants.dart
  - Align runtime template source path with actual on-disk template location so installer can resolve templates successfully. Either (A) move templates from `lib/qa_runtime_templates` to `<project_root>/qa_runtime_templates` to match `kQaRuntimeTemplateSourceRootRelativePath`, or (B) update `kQaRuntimeTemplateSourceRootRelativePath` (and any related docs/expectations) to the real location and verify install succeeds from `Run Agentic QA`.
- lib/qa_runtime_templates/ai_integration_test.dart
  - Fix runtime test app entry import to a valid Flutter target entrypoint path. Replace `import '../main.dart' as app;` with a robust import strategy (typically package import, or `../lib/main.dart` fallback) so installed `integration_test/ai_integration_test.dart` compiles in standard Flutter project structures.
- lib/qa_runtime_templates/helper/ai_semantic_dump.dart
  - Fix compile error in semantic dump helper by removing alias collision. Do not use `as ui` for both `dart:ui` and `package:flutter/semantics.dart`; assign distinct prefixes (or remove unused import) and update type references accordingly so runtime helper compiles.

