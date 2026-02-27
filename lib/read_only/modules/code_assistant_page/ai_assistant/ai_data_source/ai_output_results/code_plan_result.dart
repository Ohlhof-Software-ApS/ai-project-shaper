import 'package:ai_project_shaper/read_only/constants.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/read_only/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

class CodePlanResult extends PersistableResult {
  final String result;
  final List<String> fileNameToAddTheTaskTo;
  final List<String> tasks;
  final List<String> acceptanceCriteria;

  CodePlanResult({
    required this.result,
    required this.fileNameToAddTheTaskTo,
    required this.tasks,
    required this.acceptanceCriteria,
    required super.commitMessage,
    super.rawJson,
  });

  static List<JsonPropery> payloadProperties({bool includeAcceptanceCritera = true}) => [
        StringPropery('result'),
        ArrayPropery('fileNameToAddTheTaskTo', itemsType: JsonPropertyType.string, itemsMaxLength: 3000),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, itemsMaxLength: 30000),
        if (includeAcceptanceCritera)
          ArrayPropery('acceptanceCriteria', itemsType: JsonPropertyType.string, itemsMaxLength: 4000),
      ];

  factory CodePlanResult.fromJson(Map<String, dynamic> json, {String? rawJson}) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();
    return CodePlanResult(
      fileNameToAddTheTaskTo:
          (json['fileNameToAddTheTaskTo'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      tasks: (json['tasks'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      acceptanceCriteria:
          (json['acceptanceCriteria'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      result: json['result'],
      commitMessage: cm,
      rawJson: rawJson,
    );
  }

  Map<String, dynamic> toJson() => {
        'result': result,
        'fileNameToAddTheTaskTo': fileNameToAddTheTaskTo,
        'tasks': tasks,
        'acceptanceCriteria': acceptanceCriteria,
      };

  @override
  Map<String, String> filesToPersist() {
    return {
      'result.md': result,
      'fileNameToAddTheTaskTo.md': fileNameToAddTheTaskTo.join('\n'),
      'acceptanceCriteria.md': acceptanceCriteria.join('\n-'),
      'tasks.md': tasks.join('\n\n'),
    };
  }
}
