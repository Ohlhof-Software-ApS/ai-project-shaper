import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';

/// Persist a small text/markdown report as a regular job result.
class SimpleTextResult extends PersistableResult {
  final String fileName; // relative file name, e.g. applied_tasks.md
  final String content;

  SimpleTextResult({required this.fileName, required this.content, String? commitMessage})
      : super(commitMessage: commitMessage);

  @override
  Map<String, String> filesToPersist() {
    final name = fileName.trim().isEmpty ? 'report.md' : fileName.trim();
    return {
      name: content,
    };
  }
}
