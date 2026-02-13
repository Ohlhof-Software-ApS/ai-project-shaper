import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistant_file_helper.dart';

class GitSummaryResult extends PersistableResult {
  final String markdown;
  final String? fileName;

  GitSummaryResult({required this.markdown, this.fileName, required String commitMessage})
      : super(commitMessage: commitMessage);

  @override
  Map<String, String> filesToPersist() {
    String name = (fileName ?? '').trim();
    if (name.isEmpty) {
      final ts = PersistantFileHelper.timestampYYYYMMddHHmmsss(DateTime.now());
      name = 'ai_git_summary_$ts.md';
    }
    return {name: markdown};
  }
}
