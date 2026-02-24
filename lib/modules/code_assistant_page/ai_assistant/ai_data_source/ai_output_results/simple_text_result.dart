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
//TODO Update `SimpleTextResult` to support conversation output paths. Add `String? conversationId` and `String? answerId` properties. In its `filesToPersist()` method, if `conversationId` is provided, return `{ '$kPlanningMetaDir/conversation_$conversationId/answer_${answerId ?? DateTime.now().millisecondsSinceEpoch}.md': content }`. Otherwise, return the default fileName.
//TODO Update SimpleTextResult to include `String? conversationId` and `String? answerId`. If `conversationId` is present, override `filesToPersist()` to return `_ai_planning_meta_files/conversation_$conversationId/answer_$answerId.md`.
