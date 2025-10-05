import 'package:ai_project_shaper/project_planning/code_results_new/persistable_result.dart';
import 'package:ai_project_shaper/project_planning/open_ai/open_ai_json_property.dart';

class CodeEvaluationResult extends PersistableResult {
  final String result;
  final List<String> requirements;
  final List<String> tasks;

  CodeEvaluationResult({required this.result, required this.requirements, required this.tasks});

  static List<JsonPropery> payloadProperties() => [
        StringPropery('result', maxLength: 99999),
        ArrayPropery('requirements', itemsType: JsonPropertyType.string, maxItems: 99),
        ArrayPropery('tasks', itemsType: JsonPropertyType.string, maxItems: 99, itemsMaxLength: 1000),
      ];

  factory CodeEvaluationResult.fromJson(Map<String, dynamic> json) {
    return CodeEvaluationResult(
      requirements: (json['requirements'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      tasks: (json['tasks'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      result: json['result'],
    );
  }

  Map<String, dynamic> toJson() => {'result': result, 'requirements': requirements, 'tasks': tasks};

  @override
  Map<String, String> filesToPersist() {
    return {
      'result.txt': result,
      'requirements.txt': '-${requirements.join('\n-')}',
      'tasks.txt': '//TODO ${tasks.join('\n\n//TODO')}',
    };
  }
}
