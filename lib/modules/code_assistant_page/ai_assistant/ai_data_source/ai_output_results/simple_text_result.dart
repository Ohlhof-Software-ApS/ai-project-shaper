import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

/// Persist a small text/markdown report as a regular job result.
class SimpleTextResult extends PersistableResult {
  final String fileName; // relative file name, e.g. applied_tasks.md
  final String content;

  SimpleTextResult({required this.fileName, required this.content, String? commitMessage})
      : super(commitMessage: commitMessage);

  static List<JsonPropery> payloadProperties() => [
        StringPropery('content', maxLength: 999999),
      ];

  factory SimpleTextResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? '').toString();
    return SimpleTextResult(
      fileName: 'answer.md',
      content: (json['content'] ?? '').toString(),
      commitMessage: cm.isEmpty ? null : cm,
    );
  }

  Map<String, dynamic> toJson() => {
        'fileName': fileName,
        'content': content,
      };

  @override
  Map<String, String> filesToPersist() {
    final name = fileName.trim().isEmpty ? 'answer.md' : fileName.trim();
    return {
      name: content,
    };
  }
}
//TODO Update `SimpleTextResult` to allow the AI to specify the filename. 1. In `payloadProperties()`, add `StringPropery('fileName', maxLength: 255)`. 2. In `fromJson`, read `json['fileName']` and use it if present; fallback to `'answer.md'` only if missing.
//TODO 1. Modify `payloadProperties` to accept an optional named argument `bool fileNameRequired = false`. Add `StringPropery('fileName', maxLength: 255, required: fileNameRequired)` to the returned list. 2. Update `fromJson` to check for `json['fileName']`. If present and not empty, use it; otherwise fallback to 'answer.md'.
