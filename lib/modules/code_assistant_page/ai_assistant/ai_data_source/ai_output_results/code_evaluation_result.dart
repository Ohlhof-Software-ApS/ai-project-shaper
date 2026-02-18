import 'package:ai_project_shaper/constants.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/ai_data_source/ai_output_results/persistable_result.dart';
import 'package:ai_project_shaper/modules/code_assistant_page/ai_assistant/open_ai_impl/open_ai_json_property.dart';

class CodeEvaluationResult extends PersistableResult {
  final String result;
  final List<String> requirements;
  final List<String> tasks;

  CodeEvaluationResult(
      {required this.result, required this.requirements, required this.tasks, required super.commitMessage});

  static List<JsonPropery> payloadProperties() => [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('requirements', itemsType: JsonPropertyType.string, maxItems: 99),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 3000),
      ];

  factory CodeEvaluationResult.fromJson(Map<String, dynamic> json) {
    final cm = (json['commit_message'] ?? kEmptyCm).toString();
    return CodeEvaluationResult(
      requirements: (json['requirements'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      tasks: (json['tasks'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      result: json['result'],
      commitMessage: cm,
    );
  }

  Map<String, dynamic> toJson() => {'result': result, 'requirements': requirements, 'tasks': tasks};

  @override
  Map<String, String> filesToPersist() {
    return {
      'result.md': result,
      'requirements.md': '-${requirements.join('\n-')}',
      'tasks.md': tasks.join('\n\n'),
    };
  }
}
