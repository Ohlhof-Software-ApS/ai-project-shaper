import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

/// Persist a small text/markdown report as a regular job result.
class SimpleTextResult extends PersistableResult {
  final String fileName; // relative file name, e.g. applied_tasks.md
  final String content;

  SimpleTextResult({required this.fileName, required this.content, required super.commitMessage});

  static List<JsonPropery> payloadProperties() => [
        StringPropery('content', maxLength: 999999),
      ];

  factory SimpleTextResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();
    return SimpleTextResult(
      fileName: 'answer.md',
      content: (json['content'] ?? '').toString(),
      commitMessage: cm,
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
//TODO Rename default SimpleTextResult output file only when conversationId is provided (keep legacy default otherwise): update SimpleTextResult.fromJson or adjust in DS before returning the result: if conversationId != null set fileName = "$kPlanningMetaDir/conversation_${conversationId}/answer_${conversationId}_${timestamp}.md".
